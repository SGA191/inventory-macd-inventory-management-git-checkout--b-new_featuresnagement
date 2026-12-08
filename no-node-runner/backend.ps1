# Stand-in for server/main.py (FastAPI) on machines without Python.
# Serves the same /api routes from server/data/*.json on http://localhost:8001 (localhost only).
# Mirrors main.py behaviour, including 404 for routes main.py does not implement (/api/tasks, /api/purchase-orders).
param([int]$Port = 8001)
$ErrorActionPreference = 'Stop'
$DataDir = Join-Path (Split-Path $PSScriptRoot -Parent) 'server\data'
$AllowedOrigin = 'http://localhost:3000'

function Get-JsonList([string]$file) {
    $parsed = ConvertFrom-Json (Get-Content -LiteralPath (Join-Path $DataDir $file) -Raw -Encoding UTF8)
    $list = New-Object System.Collections.ArrayList
    foreach ($i in $parsed) { [void]$list.Add($i) }
    return , ([object[]]$list.ToArray())
}
function Get-JsonObject([string]$file) {
    ConvertFrom-Json (Get-Content -LiteralPath (Join-Path $DataDir $file) -Raw -Encoding UTF8)
}

$inventory = Get-JsonList 'inventory.json'
$orders    = Get-JsonList 'orders.json'
$demand    = Get-JsonList 'demand_forecasts.json'
$backlog   = Get-JsonList 'backlog_items.json'
$trans     = Get-JsonList 'transactions.json'
$pos       = Get-JsonList 'purchase_orders.json'
$spending  = Get-JsonObject 'spending.json'
$restockCatalog = Get-JsonList 'restock_catalog.json'
# Restock orders submitted through the API: in memory only, reset when this script restarts (like main.py).
$restockOrders = New-Object System.Collections.ArrayList

$QuarterMap = @{
    'Q1-2025' = @('2025-01', '2025-02', '2025-03')
    'Q2-2025' = @('2025-04', '2025-05', '2025-06')
    'Q3-2025' = @('2025-07', '2025-08', '2025-09')
    'Q4-2025' = @('2025-10', '2025-11', '2025-12')
}

function Send-Raw($ctx, [string]$body, [int]$status, [string]$type) {
    $res = $ctx.Response
    $res.StatusCode = $status
    $res.ContentType = $type
    # Any page served from localhost (any port) may call the API; other origins get no CORS headers
    $origin = $ctx.Request.Headers['Origin']
    if ($origin -match '^http://localhost:\d+$') {
        $res.Headers['Access-Control-Allow-Origin'] = $origin
        $res.Headers['Access-Control-Allow-Methods'] = 'GET, POST, PATCH, DELETE, OPTIONS'
        $res.Headers['Access-Control-Allow-Headers'] = 'Content-Type'
    }
    $bytes = [Text.Encoding]::UTF8.GetBytes($body)
    $res.ContentLength64 = $bytes.Length
    $res.OutputStream.Write($bytes, 0, $bytes.Length)
    $res.OutputStream.Close()
    Write-Host ("{0} {1} -> {2}" -f $ctx.Request.HttpMethod, $ctx.Request.Url.PathAndQuery, $status)
}
function Send-Json($ctx, $obj, [int]$status = 200) {
    Send-Raw $ctx (ConvertTo-Json -InputObject $obj -Depth 20 -Compress) $status 'application/json; charset=utf-8'
}

function Select-Filtered($items, $warehouse, $category, $status) {
    $f = @($items)
    if ($warehouse -and $warehouse -ne 'all') { $f = @($f | Where-Object { $_.warehouse -ceq $warehouse }) }
    if ($category  -and $category  -ne 'all') { $f = @($f | Where-Object { "$($_.category)" -eq $category }) }
    if ($status    -and $status    -ne 'all') { $f = @($f | Where-Object { "$($_.status)" -eq $status }) }
    return , $f
}
function Select-ByMonth($items, $month) {
    $items = @($items)
    if (-not $month -or $month -eq 'all') { return , $items }
    $needles = $null
    if ($month.StartsWith('Q')) {
        if (-not $QuarterMap.ContainsKey($month)) { return , $items }
        $needles = $QuarterMap[$month]
    } else { $needles = @($month) }
    $out = New-Object System.Collections.ArrayList
    foreach ($it in $items) {
        $d = "$($it.order_date)"
        foreach ($n in $needles) { if ($d.Contains($n)) { [void]$out.Add($it); break } }
    }
    return , ([object[]]$out.ToArray())
}
function Get-Sum($items, [scriptblock]$expr) {
    $t = 0.0
    foreach ($i in $items) { $t += [double](& $expr $i) }
    return $t
}
function Get-QuarterOf([string]$d) {
    foreach ($q in 'Q1-2025', 'Q2-2025', 'Q3-2025', 'Q4-2025') {
        foreach ($m in $QuarterMap[$q]) { if ($d.Contains($m)) { return $q } }
    }
    return $null
}

# ---- Restocking (port of build_restock_* in server/main.py; keep the two in sync) ----
# Trends worth restocking, in priority order. 'decreasing' items are never recommended.
$TrendRank = @{ 'increasing' = 0; 'stable' = 1 }

# Money is handled in integer cents so budget maths never suffers float rounding.
function ConvertTo-Cents($amount) { return [long][math]::Round([double]$amount * 100) }

function Compare-Candidate($a, $b) {
    $r = $TrendRank[$a.trend] - $TrendRank[$b.trend]; if ($r -ne 0) { return $r }
    $r = $b.shortage - $a.shortage; if ($r -ne 0) { return $r }
    return [string]::CompareOrdinal($a.sku, $b.sku)   # ordinal, so ties order like Python's string compare
}

# Forecast items that need stock, in priority order. Forecast SKUs are joined to restock_catalog.json
# because they mostly do not exist in inventory.json. shortage = forecasted demand - stock on hand.
function Get-RestockCandidates {
    $catalog = @{}
    foreach ($c in $restockCatalog) { $catalog[[string]$c.sku] = $c }
    $list = New-Object System.Collections.ArrayList
    foreach ($f in $demand) {
        $entry = $catalog[[string]$f.item_sku]
        if (-not $entry -or -not $TrendRank.ContainsKey([string]$f.trend)) { continue }
        $shortage = [int]$f.forecasted_demand - [int]$entry.stock_on_hand
        if ($shortage -le 0) { continue }
        [void]$list.Add([pscustomobject]@{
            sku = [string]$f.item_sku; item_name = [string]$f.item_name; trend = [string]$f.trend
            forecasted_demand = [int]$f.forecasted_demand; stock_on_hand = [int]$entry.stock_on_hand
            shortage = $shortage; unit_cost = [double]$entry.unit_cost; supplier = [string]$entry.supplier
            lead_time_days = [int]$entry.lead_time_days
        })
    }
    # Insertion sort: tiny list, and it keeps the comparison fully under our control
    $arr = [object[]]$list.ToArray()
    for ($i = 1; $i -lt $arr.Count; $i++) {
        $x = $arr[$i]; $j = $i - 1
        while ($j -ge 0 -and (Compare-Candidate $arr[$j] $x) -gt 0) { $arr[$j + 1] = $arr[$j]; $j-- }
        $arr[$j + 1] = $x
    }
    return , $arr
}

# Spend the budget down the priority list. Each item gets min(shortage, what the remaining budget can buy).
# An item that cannot afford one unit is skipped (a cheaper item further down may still fit); only the
# first item that does not fit completely is partially funded.
function Get-RestockRecommendations([double]$budget) {
    $cands = Get-RestockCandidates
    $fullCents = [long]0
    foreach ($c in $cands) { $fullCents += [long]$c.shortage * (ConvertTo-Cents $c.unit_cost) }
    # Slider upper bound: cost of covering every shortage, rounded up to the next $1,000
    $maxBudget = [long]([math]::Ceiling($fullCents / 100000.0)) * 1000

    $remaining = ConvertTo-Cents $budget
    $spent = [long]0
    $items = New-Object System.Collections.ArrayList
    foreach ($c in $cands) {
        $unit = ConvertTo-Cents $c.unit_cost
        $qty = [long][math]::Min([long]$c.shortage, [long][math]::Floor([double]$remaining / $unit))
        if ($qty -le 0) { continue }
        $line = $qty * $unit
        $remaining -= $line
        $spent += $line
        [void]$items.Add([ordered]@{
            sku = $c.sku; item_name = $c.item_name; trend = $c.trend
            forecasted_demand = $c.forecasted_demand; stock_on_hand = $c.stock_on_hand; shortage = $c.shortage
            recommended_quantity = [int]$qty; unit_cost = $c.unit_cost; line_total = $line / 100
            lead_time_days = $c.lead_time_days; supplier = $c.supplier; fully_funded = ($qty -eq $c.shortage)
        })
    }
    # An order arrives when its slowest item does
    $lead = 0
    foreach ($i in $items) { if ($i.lead_time_days -gt $lead) { $lead = $i.lead_time_days } }
    return [ordered]@{
        budget = $budget; max_budget = $maxBudget; spent = $spent / 100; remaining = $remaining / 100
        total_cost = $spent / 100; lead_time_days = $lead; items = [object[]]$items.ToArray()
    }
}

function Read-JsonBody($req) {
    $reader = New-Object System.IO.StreamReader($req.InputStream, [Text.Encoding]::UTF8)
    try { $text = $reader.ReadToEnd() } finally { $reader.Dispose() }
    if (-not $text) { return $null }
    try { return ConvertFrom-Json $text } catch { return $null }
}

# POST /api/restocking/orders. Prices and lead times come from the server, never the client.
function New-RestockOrder($ctx) {
    $body = Read-JsonBody $ctx.Request
    # 422: malformed body (mirrors the Pydantic validation errors in main.py)
    $budget = 0.0
    if ($null -eq $body -or $null -eq $body.budget -or -not [double]::TryParse([string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0}', $body.budget), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$budget) -or $budget -lt 0) {
        Send-Json $ctx @{ detail = 'budget must be a number >= 0' } 422; return
    }
    $requested = @($body.items)
    if ($null -eq $body.items -or $requested.Count -lt 1) { Send-Json $ctx @{ detail = 'items must contain at least one entry' } 422; return }
    foreach ($r in $requested) {
        $q = 0.0
        $ok = $r -and $r.sku -is [string] -and $null -ne $r.quantity -and [double]::TryParse([string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0}', $r.quantity), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$q)
        if (-not $ok -or $q -le 0 -or $q -ne [math]::Floor($q)) {
            Send-Json $ctx @{ detail = 'each item needs a sku and a whole-number quantity > 0' } 422; return
        }
    }

    $candidates = @{}
    foreach ($c in (Get-RestockCandidates)) { $candidates[$c.sku] = $c }
    $lines = New-Object System.Collections.ArrayList
    $seen = @{}
    $totalCents = [long]0
    foreach ($r in $requested) {
        $sku = [string]$r.sku
        $qty = [int][double]$r.quantity
        if ($seen.ContainsKey($sku)) { Send-Json $ctx @{ detail = "Duplicate SKU $sku" } 400; return }
        $seen[$sku] = $true
        $cand = $candidates[$sku]
        if (-not $cand) { Send-Json $ctx @{ detail = "SKU $sku is not eligible for restocking" } 400; return }
        if ($qty -gt $cand.shortage) {
            Send-Json $ctx @{ detail = "Quantity $qty for $sku exceeds the shortage of $($cand.shortage)" } 400; return
        }
        $lineCents = [long]$qty * (ConvertTo-Cents $cand.unit_cost)
        $totalCents += $lineCents
        [void]$lines.Add([ordered]@{
            sku = $cand.sku; item_name = $cand.item_name; quantity = $qty; unit_cost = $cand.unit_cost
            line_total = $lineCents / 100; lead_time_days = $cand.lead_time_days; supplier = $cand.supplier
        })
    }
    if ($totalCents -gt (ConvertTo-Cents $budget)) { Send-Json $ctx @{ detail = 'Order total exceeds the budget' } 400; return }

    $lead = 0
    foreach ($l in $lines) { if ($l.lead_time_days -gt $lead) { $lead = $l.lead_time_days } }
    $now = Get-Date
    $now = $now.AddTicks(-($now.Ticks % 10000000))   # whole seconds, like the other data files
    $number = 'RST-{0}-{1}' -f $now.Year, ($restockOrders.Count + 1).ToString('0000')
    $order = [ordered]@{
        id = $number; order_number = $number; created_at = $now.ToString('s'); status = 'Submitted'
        budget = $budget; items = [object[]]$lines.ToArray(); total_cost = $totalCents / 100
        lead_time_days = $lead; expected_delivery = $now.AddDays($lead).ToString('s')
    }
    [void]$restockOrders.Add($order)
    Send-Json $ctx $order 201
}

function Invoke-Route($ctx) {
    $req = $ctx.Request
    if ($req.HttpMethod -eq 'OPTIONS') { Send-Raw $ctx '' 200 'text/plain'; return }
    $path = $req.Url.AbsolutePath
    if ($path.Length -gt 1) { $path = $path.TrimEnd('/') }
    $q = $req.QueryString
    $warehouse = $q['warehouse']; $category = $q['category']; $status = $q['status']; $month = $q['month']

    if ($req.HttpMethod -eq 'POST' -and $path -eq '/api/restocking/orders') { New-RestockOrder $ctx; return }
    if ($req.HttpMethod -ne 'GET') { Send-Json $ctx @{ detail = 'Not Found' } 404; return }

    switch -Regex ($path) {
        '^/$' { Send-Json $ctx ([ordered]@{ message = 'Factory Inventory Management System API'; version = '1.0.0' }); return }
        '^/docs$' {
            $html = '<!DOCTYPE html><html><head><meta charset="utf-8"><title>Factory Inventory Management System - API</title>' +
                '<style>body{font-family:sans-serif;margin:2rem}code{background:#eee;padding:2px 6px}</style></head><body>' +
                '<h1>Factory Inventory Management System API</h1>' +
                '<p>PowerShell stand-in for the FastAPI backend (no Python on this machine). Filters: warehouse, category, status, month.</p><ul>' +
                '<li><a href="/api/inventory">/api/inventory</a></li><li><code>/api/inventory/{id}</code></li>' +
                '<li><a href="/api/orders">/api/orders</a></li><li><code>/api/orders/{id}</code></li>' +
                '<li><a href="/api/demand">/api/demand</a></li><li><a href="/api/backlog">/api/backlog</a></li>' +
                '<li><a href="/api/dashboard/summary">/api/dashboard/summary</a></li>' +
                '<li><a href="/api/spending/summary">/api/spending/summary</a></li><li><a href="/api/spending/monthly">/api/spending/monthly</a></li>' +
                '<li><a href="/api/spending/categories">/api/spending/categories</a></li><li><a href="/api/spending/transactions">/api/spending/transactions</a></li>' +
                '<li><a href="/api/reports/quarterly">/api/reports/quarterly</a></li><li><a href="/api/reports/monthly-trends">/api/reports/monthly-trends</a></li>' +
                '<li><a href="/api/restocking/recommendations?budget=5000">/api/restocking/recommendations?budget=</a></li>' +
                '<li><a href="/api/restocking/orders">/api/restocking/orders</a> (GET lists, POST submits)</li>' +
                '</ul></body></html>'
            Send-Raw $ctx $html 200 'text/html; charset=utf-8'; return
        }
        '^/api/inventory$' { Send-Json $ctx (Select-Filtered $inventory $warehouse $category $null); return }
        '^/api/inventory/(.+)$' {
            $id = [Uri]::UnescapeDataString($Matches[1])
            $hit = $inventory | Where-Object { $_.id -ceq $id } | Select-Object -First 1
            if ($hit) { Send-Json $ctx $hit } else { Send-Json $ctx @{ detail = 'Item not found' } 404 }
            return
        }
        '^/api/orders$' {
            $f = Select-Filtered $orders $warehouse $category $status
            Send-Json $ctx (Select-ByMonth $f $month); return
        }
        '^/api/orders/(.+)$' {
            $id = [Uri]::UnescapeDataString($Matches[1])
            $hit = $orders | Where-Object { $_.id -ceq $id } | Select-Object -First 1
            if ($hit) { Send-Json $ctx $hit } else { Send-Json $ctx @{ detail = 'Order not found' } 404 }
            return
        }
        '^/api/demand$' { Send-Json $ctx $demand; return }
        '^/api/backlog$' {
            $out = New-Object System.Collections.ArrayList
            foreach ($b in $backlog) {
                $copy = [ordered]@{}
                foreach ($p in $b.PSObject.Properties) { $copy[$p.Name] = $p.Value }
                $copy['has_purchase_order'] = [bool]($pos | Where-Object { $_.backlog_item_id -ceq $b.id })
                [void]$out.Add($copy)
            }
            Send-Json $ctx ([object[]]$out.ToArray()); return
        }
        '^/api/dashboard/summary$' {
            $inv = Select-Filtered $inventory $warehouse $category $null
            $ord = Select-ByMonth (Select-Filtered $orders $warehouse $category $status) $month
            $low = @($inv | Where-Object { $_.quantity_on_hand -le $_.reorder_point }).Count
            $pend = @($ord | Where-Object { $_.status -ceq 'Processing' -or $_.status -ceq 'Backordered' }).Count
            Send-Json $ctx ([ordered]@{
                total_inventory_value = [math]::Round((Get-Sum $inv { param($i) $i.quantity_on_hand * $i.unit_cost }), 2)
                low_stock_items       = $low
                pending_orders        = $pend
                total_backlog_items   = $backlog.Count
                total_orders_value    = (Get-Sum $ord { param($o) $o.total_value })
            }); return
        }
        '^/api/spending/summary$'      { Send-Json $ctx $spending.spending_summary; return }
        '^/api/spending/monthly$'      { Send-Json $ctx $spending.monthly_spending; return }
        '^/api/spending/categories$'   { Send-Json $ctx $spending.category_spending; return }
        '^/api/spending/transactions$' { Send-Json $ctx $trans; return }
        '^/api/reports/quarterly$' {
            $qs = @{}
            foreach ($o in $orders) {
                $qn = Get-QuarterOf "$($o.order_date)"
                if (-not $qn) { continue }
                if (-not $qs.ContainsKey($qn)) {
                    $qs[$qn] = [ordered]@{ quarter = $qn; total_orders = 0; total_revenue = 0.0; delivered_orders = 0; avg_order_value = 0 }
                }
                $qs[$qn].total_orders += 1
                $qs[$qn].total_revenue += [double]$o.total_value
                if ($o.status -ceq 'Delivered') { $qs[$qn].delivered_orders += 1 }
            }
            $res = New-Object System.Collections.ArrayList
            foreach ($k in ($qs.Keys | Sort-Object)) {
                $d = $qs[$k]
                if ($d.total_orders -gt 0) {
                    $d.avg_order_value = [math]::Round($d.total_revenue / $d.total_orders, 2)
                    $d.fulfillment_rate = [math]::Round(($d.delivered_orders / $d.total_orders) * 100, 1)
                }
                [void]$res.Add($d)
            }
            Send-Json $ctx ([object[]]$res.ToArray()); return
        }
        '^/api/reports/monthly-trends$' {
            $ms = @{}
            foreach ($o in $orders) {
                $od = "$($o.order_date)"
                if (-not $od -or $od.Length -lt 7) { continue }
                $m = $od.Substring(0, 7)
                if (-not $ms.ContainsKey($m)) { $ms[$m] = [ordered]@{ month = $m; order_count = 0; revenue = 0.0; delivered_count = 0 } }
                $ms[$m].order_count += 1
                $ms[$m].revenue += [double]$o.total_value
                if ($o.status -ceq 'Delivered') { $ms[$m].delivered_count += 1 }
            }
            $res = New-Object System.Collections.ArrayList
            foreach ($k in ($ms.Keys | Sort-Object)) { [void]$res.Add($ms[$k]) }
            Send-Json $ctx ([object[]]$res.ToArray()); return
        }
        '^/api/restocking/recommendations$' {
            # Parse with the invariant culture so "1234.5" works on a machine with a German locale
            $b = 0.0
            if ($q['budget']) {
                if (-not [double]::TryParse($q['budget'], [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$b) -or $b -lt 0) {
                    Send-Json $ctx @{ detail = 'budget must be a number >= 0' } 422; return
                }
            }
            Send-Json $ctx (Get-RestockRecommendations $b); return
        }
        '^/api/restocking/orders$' {
            $arr = [object[]]$restockOrders.ToArray()
            [array]::Reverse($arr)   # newest first
            Send-Json $ctx $arr; return
        }
        default { Send-Json $ctx @{ detail = 'Not Found' } 404; return }
    }
}

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://localhost:$Port/")
$listener.Start()
Write-Host "Backend (PowerShell stand-in) listening on http://localhost:$Port  (docs: http://localhost:$Port/docs)"
try {
    while ($listener.IsListening) {
        $ctx = $listener.GetContext()
        try { Invoke-Route $ctx }
        catch {
            Write-Host "ERROR: $($_.Exception.Message)"
            try { Send-Json $ctx @{ detail = 'Internal Server Error' } 500 } catch {}
        }
    }
} finally { $listener.Stop() }
