// Sirf apne start page (ui/newtab.html) ko API milti hai. Baaki websites ko kuch expose nahi hota.
const { contextBridge, ipcRenderer } = require('electron');
if (location.protocol === 'file:' && /\/ui\/newtab\.html$/.test(location.pathname)) {
  contextBridge.exposeInMainWorld('ntp', {
    get: () => ipcRenderer.invoke('ntp:get'),
    set: (p) => ipcRenderer.invoke('ntp:set', p),
    go: (u) => ipcRenderer.invoke('ntp:go', u),
    search: (t) => ipcRenderer.invoke('ntp:search', t)
  });
}
