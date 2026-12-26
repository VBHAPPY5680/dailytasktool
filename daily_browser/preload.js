const { contextBridge, ipcRenderer } = require('electron');
contextBridge.exposeInMainWorld('dub', {
  call: (name, arg) => ipcRenderer.invoke('dub:' + name, arg),
  on: (fn) => ipcRenderer.on('dub:state', (e, s) => fn(s)),
  onCmd: (fn) => ipcRenderer.on('dub:cmd', (e, c) => fn(c))
});
