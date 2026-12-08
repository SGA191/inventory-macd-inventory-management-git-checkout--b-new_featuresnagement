<template>
  <div class="restocking">
    <div class="page-header">
      <h2>{{ t('restocking.title') }}</h2>
      <p>{{ t('restocking.description') }}</p>
    </div>

    <div v-if="loading" class="loading">{{ t('common.loading') }}</div>
    <div v-else-if="loadError && !rec" class="error">{{ loadError }}</div>
    <div v-else-if="rec">
      <div class="card budget-card">
        <div class="card-header">
          <h3 class="card-title">{{ t('restocking.budgetTitle') }}</h3>
          <span class="budget-value">{{ formatBudget(budget) }}</span>
        </div>

        <template v-if="maxBudget > 0">
          <input
            v-model.number="budget"
            class="budget-slider"
            type="range"
            min="0"
            :max="maxBudget"
            :step="BUDGET_STEP"
            :aria-label="t('restocking.budgetTitle')"
          />
          <div class="slider-scale">
            <span>{{ formatBudget(0) }}</span>
            <span>{{ formatBudget(maxBudget) }}</span>
          </div>
          <p class="hint">{{ t('restocking.budgetHint') }}</p>
        </template>
        <p v-else class="hint">{{ t('restocking.noShortage') }}</p>
      </div>

      <div class="stats-grid">
        <div class="stat-card info">
          <div class="stat-label">{{ t('restocking.tiles.budget') }}</div>
          <div class="stat-value">{{ formatBudget(rec.budget) }}</div>
        </div>
        <div class="stat-card success">
          <div class="stat-label">{{ t('restocking.tiles.spent') }}</div>
          <div class="stat-value">{{ formatMoney(rec.spent) }}</div>
        </div>
        <div class="stat-card">
          <div class="stat-label">{{ t('restocking.tiles.remaining') }}</div>
          <div class="stat-value">{{ formatMoney(rec.remaining) }}</div>
        </div>
        <div class="stat-card warning">
          <div class="stat-label">{{ t('restocking.tiles.leadTime') }}</div>
          <div class="stat-value">{{ rec.lead_time_days > 0 ? t('restocking.days', { count: rec.lead_time_days }) : '-' }}</div>
        </div>
      </div>

      <div v-if="loadError" class="error">{{ loadError }}</div>
      <div v-if="submitError" class="error">{{ submitError }}</div>
      <div v-if="submittedOrder" class="success-banner">
        <span>
          {{ t('restocking.submitSuccess', { number: submittedOrder.order_number, days: submittedOrder.lead_time_days }) }}
        </span>
        <router-link to="/orders" class="banner-link">{{ t('restocking.viewOrders') }}</router-link>
      </div>

      <div class="card">
        <div class="card-header">
          <h3 class="card-title">{{ t('restocking.recommendations') }} ({{ rec.items.length }})</h3>
          <button
            class="primary-btn"
            type="button"
            :disabled="!canPlaceOrder"
            @click="placeOrder"
          >
            {{ submitting ? t('restocking.placingOrder') : t('restocking.placeOrder') }}
          </button>
        </div>

        <div v-if="rec.items.length === 0 && maxBudget > 0" class="empty-state">{{ t('restocking.empty') }}</div>
        <div v-else-if="rec.items.length > 0" class="table-container">
          <table>
            <thead>
              <tr>
                <th>{{ t('restocking.table.item') }}</th>
                <th>{{ t('restocking.table.trend') }}</th>
                <th class="num">{{ t('restocking.table.forecast') }}</th>
                <th class="num">{{ t('restocking.table.stock') }}</th>
                <th class="num">{{ t('restocking.table.shortage') }}</th>
                <th class="num">{{ t('restocking.table.quantity') }}</th>
                <th class="num">{{ t('restocking.table.unitCost') }}</th>
                <th class="num">{{ t('restocking.table.lineTotal') }}</th>
                <th class="num">{{ t('restocking.table.leadTime') }}</th>
                <th>{{ t('restocking.table.supplier') }}</th>
                <th>{{ t('restocking.table.funding') }}</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="item in rec.items" :key="item.sku">
                <td>
                  <strong>{{ translateProductName(item.item_name) }}</strong>
                  <div class="sku">{{ item.sku }}</div>
                </td>
                <td><span :class="['badge', item.trend]">{{ t('trends.' + item.trend) }}</span></td>
                <td class="num">{{ item.forecasted_demand.toLocaleString() }}</td>
                <td class="num">{{ item.stock_on_hand.toLocaleString() }}</td>
                <td class="num">{{ item.shortage.toLocaleString() }}</td>
                <td class="num"><strong>{{ item.recommended_quantity.toLocaleString() }}</strong></td>
                <td class="num">{{ formatMoney(item.unit_cost) }}</td>
                <td class="num"><strong>{{ formatMoney(item.line_total) }}</strong></td>
                <td class="num">{{ t('restocking.days', { count: item.lead_time_days }) }}</td>
                <td>{{ item.supplier }}</td>
                <td>
                  <span :class="['badge', item.fully_funded ? 'success' : 'warning']">
                    {{ item.fully_funded ? t('restocking.full') : t('restocking.partial') }}
                  </span>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>
    </div>
  </div>
</template>

<script>
import { ref, computed, watch, onMounted, onBeforeUnmount } from 'vue'
import { api } from '../api'
import { useI18n } from '../composables/useI18n'
import { formatCurrency, formatCurrencyWithDecimals } from '../utils/currency'

// Slider granularity in USD, and how long to wait after the last slider move before asking the server
const BUDGET_STEP = 250
const DEBOUNCE_MS = 250

export default {
  name: 'Restocking',
  setup() {
    const { t, currentCurrency, translateProductName } = useI18n()

    const loading = ref(true)
    const loadError = ref(null)
    const submitError = ref(null)
    const submitting = ref(false)
    const submittedOrder = ref(null)

    const budget = ref(0)
    const maxBudget = ref(0)
    // Latest server recommendation for `rec.budget`; the table and tiles render from this, not from the slider
    const rec = ref(null)
    // True from a slider move until its recommendation arrives, so Place Order never submits a stale list
    const pending = ref(false)

    // The slider is set programmatically during the first load; ignore those changes until we are ready
    let initialised = false
    let debounceTimer = null
    // Responses can arrive out of order while dragging; only the newest request may update the screen
    let latestRequest = 0

    // Money is stored in USD on the server. formatCurrency converts to JPY when the locale is Japanese.
    const formatBudget = (usd) => formatCurrency(usd, currentCurrency.value)
    const formatMoney = (usd) => formatCurrencyWithDecimals(usd, currentCurrency.value, 2)

    const canPlaceOrder = computed(() => {
      return !!rec.value && rec.value.items.length > 0 && !pending.value && !submitting.value
    })

    const fetchRecommendations = async () => {
      const requestId = ++latestRequest
      try {
        const data = await api.getRestockRecommendations(budget.value)
        if (requestId !== latestRequest) return
        rec.value = data
        loadError.value = null
      } catch (err) {
        if (requestId !== latestRequest) return
        loadError.value = t('restocking.loadError') + ': ' + errorText(err)
      } finally {
        if (requestId === latestRequest) pending.value = false
      }
    }

    const loadInitial = async () => {
      try {
        loading.value = true
        // A budget of 0 is only used to learn the slider range (maxBudget)
        const probe = await api.getRestockRecommendations(0)
        maxBudget.value = probe.max_budget
        // Start at roughly 40% of the full restock cost, snapped to the slider step
        budget.value = Math.round((probe.max_budget * 0.4) / BUDGET_STEP) * BUDGET_STEP
        await fetchRecommendations()
        if (!rec.value) rec.value = probe
      } catch (err) {
        loadError.value = t('restocking.loadError') + ': ' + errorText(err)
      } finally {
        loading.value = false
        initialised = true
      }
    }

    watch(budget, () => {
      if (!initialised) return
      // Moving the slider invalidates the previous submission result
      submittedOrder.value = null
      submitError.value = null
      pending.value = true
      clearTimeout(debounceTimer)
      debounceTimer = setTimeout(fetchRecommendations, DEBOUNCE_MS)
    })

    const placeOrder = async () => {
      if (!canPlaceOrder.value) return
      try {
        submitting.value = true
        submitError.value = null
        submittedOrder.value = null
        // Send only SKU and quantity: the server recomputes prices, totals and lead time itself
        submittedOrder.value = await api.submitRestockOrder({
          budget: rec.value.budget,
          items: rec.value.items.map(item => ({ sku: item.sku, quantity: item.recommended_quantity }))
        })
      } catch (err) {
        submitError.value = t('restocking.submitError') + ': ' + errorText(err)
      } finally {
        submitting.value = false
      }
    }

    // FastAPI puts the reason in response.data.detail (a string, or a list for 422 validation errors)
    const errorText = (err) => {
      const detail = err && err.response && err.response.data && err.response.data.detail
      if (detail) return typeof detail === 'string' ? detail : JSON.stringify(detail)
      return err.message
    }

    onMounted(loadInitial)
    onBeforeUnmount(() => clearTimeout(debounceTimer))

    return {
      t,
      BUDGET_STEP,
      loading,
      loadError,
      submitError,
      submitting,
      submittedOrder,
      budget,
      maxBudget,
      rec,
      canPlaceOrder,
      formatBudget,
      formatMoney,
      translateProductName,
      placeOrder
    }
  }
}
</script>

<style scoped>
.budget-card {
  margin-bottom: 1.25rem;
}

.budget-value {
  font-size: 1.75rem;
  font-weight: 700;
  color: #0f172a;
  letter-spacing: -0.025em;
}

.budget-slider {
  width: 100%;
  margin: 0.5rem 0 0.25rem;
  accent-color: #2563eb;
  cursor: pointer;
}

.slider-scale {
  display: flex;
  justify-content: space-between;
  font-size: 0.813rem;
  color: #64748b;
}

.hint {
  margin-top: 0.75rem;
  font-size: 0.875rem;
  color: #64748b;
}

.primary-btn {
  background: #2563eb;
  color: #ffffff;
  border: none;
  border-radius: 8px;
  padding: 0.625rem 1.25rem;
  font-size: 0.938rem;
  font-weight: 600;
  cursor: pointer;
  transition: background-color 0.15s ease;
}

.primary-btn:hover:not(:disabled) {
  background: #1d4ed8;
}

.primary-btn:disabled {
  background: #cbd5e1;
  color: #64748b;
  cursor: not-allowed;
}

.success-banner {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 1rem;
  background: #ecfdf5;
  border: 1px solid #a7f3d0;
  color: #065f46;
  padding: 1rem;
  border-radius: 8px;
  margin: 1rem 0;
  font-size: 0.938rem;
}

.banner-link {
  color: #065f46;
  font-weight: 600;
  white-space: nowrap;
}

.empty-state {
  text-align: center;
  padding: 2rem;
  color: #64748b;
  font-size: 0.938rem;
}

th.num,
td.num {
  text-align: right;
  white-space: nowrap;
}

.sku {
  font-size: 0.75rem;
  color: #64748b;
}
</style>
