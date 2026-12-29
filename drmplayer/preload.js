const { contextBridge, ipcRenderer } = require('electron');
contextBridge.exposeInMainWorld('host', {
  job: () => ipcRenderer.invoke('job'),
  widevine: () => ipcRenderer.invoke('widevine'),
  status: (t) => ipcRenderer.send('status', t),
  position: (ms, state) => ipcRenderer.send('position', ms, state),
  error: (t) => ipcRenderer.send('error', t),
  ended: () => ipcRenderer.send('ended'),
  quit: () => ipcRenderer.send('quit'),
});
