// Replaces Vite's dev pipeline: compiles the unchanged client/src/*.vue files in the browser.
const { loadModule } = window['vue3-sfc-loader']

const options = {
  moduleCache: { vue: Vue, 'vue-router': VueRouter, axios: axios },
  async getFile(url) {
    const res = await fetch(url)
    if (!res.ok) throw Object.assign(new Error(res.statusText + ' ' + url), { res })
    // Everything that is not a .vue file is an ES module (.js or extensionless like './api', which the
    // server resolves to .js). The loader only parses ES `import`/`export` for type '.mjs'.
    const type = /\.vue$/.test(url) ? undefined : '.mjs'
    return { type, getContentData: asBinary => (asBinary ? res.arrayBuffer() : res.text()) }
  },
  addStyle(textContent) {
    const style = Object.assign(document.createElement('style'), { textContent })
    document.head.insertBefore(style, document.head.getElementsByTagName('style')[0] || null)
  },
}

loadModule('/src/main.js', options).catch(err => {
  console.error('Failed to start app', err)
  document.getElementById('app').textContent = 'Failed to start app: ' + err
})
