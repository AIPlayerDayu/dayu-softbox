'use strict';
const { contextBridge, ipcRenderer } = require('electron');
contextBridge.exposeInMainWorld('softbox', {
  initial: () => ipcRenderer.invoke('softbox:initial'),
  action: (action, input) => ipcRenderer.invoke('softbox:action', action, input),
  subscribe: callback => {
    const listener = (_, value) => callback(value);
    ipcRenderer.on('softbox:state', listener);
    return () => ipcRenderer.removeListener('softbox:state', listener);
  }
});
