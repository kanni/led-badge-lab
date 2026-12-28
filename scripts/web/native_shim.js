/* LED Lab iOS bridge. Does nothing in a normal browser. */
(()=>{
  const port=window.webkit?.messageHandlers?.ledlab;
  if(!port)return;
  document.documentElement.classList.add('native');
  let next=1;const open=new Map;
  const call=(cmd,body={},onStatus)=>new Promise((resolve,reject)=>{
    const id=next++;open.set(id,{resolve,reject,onStatus});
    try{port.postMessage({id,cmd,...body})}catch(e){open.delete(id);reject(e)}
  });
  // Swift calls this with {id, type: 'status' | 'done' | 'error', message, code}
  window.__ledLabEvent=ev=>{
    const c=open.get(ev.id);if(!c)return;
    if(ev.type==='status'){c.onStatus?.(ev.message);return}
    open.delete(ev.id);
    if(ev.type==='done')c.resolve(ev.message||'');
    else c.reject(Object.assign(Error(ev.message||'Something went wrong.'),{code:ev.code||'failed'}));
  };
  const base64=bytes=>{let s='';for(const b of bytes)s+=String.fromCharCode(b);return btoa(s)};
  window.LabNative={
    send:(bytes,onStatus,careful=false)=>call('send',{data:base64(bytes),careful},onStatus),
    cancel:()=>call('cancel'),
    copy:text=>call('copy',{text}),
    save:(name,text)=>call('save',{name,text}),
    openSettings:()=>call('settings')
  };
})();
