const root = document.documentElement;
const params = new URLSearchParams(location.search);
const mode = params.get('mode');
root.dataset.mode = mode === 'light' ? 'light' : 'dark';
const states = new Set(['full', 'locked', 'empty', 'error', 'loading']);
root.dataset.state = states.has(params.get('state')) ? params.get('state') : 'full';
root.dataset.view = ['detail','list','home'].includes(params.get('view')) ? params.get('view') : (root.dataset.state==='full'?'home':'list');
const icon = (name, className = '') => `<svg aria-hidden="true" class="${className}"><use href="#i-${name}"/></svg>`;
const escapeHtml = value => String(value).replace(/[&<>"']/g, c => ({'&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;'}[c]));
const items = [
  {id:'mail',title:'Mailroom',username:'demo@null.example',site:'mail.null.example',kind:'login',folder:'Personal',favourite:true,tags:['Personal','Email'],note:'Personal email for this demo.'},
  {id:'cloud',title:'Cloud desk',username:'demo@null.example',site:'cloud.null.example',kind:'login',folder:'Work',favourite:true,tags:['Work'],note:'A synthetic account for work files.'},
  {id:'notebook',title:'Notebook',username:'demo@null.example',site:'notes.null.example',kind:'login',folder:'Personal',favourite:false,tags:['Personal'],note:'A synthetic notebook account.'},
  {id:'runner',title:'Build runner',username:'API key',site:'runner.null.example',kind:'apiKey',folder:'Work',favourite:false,tags:['Work'],note:'Synthetic API key. No live service.'},
  {id:'studio',title:'Studio notes',username:'Secure note',site:'',kind:'note',folder:'Personal',favourite:true,tags:['Personal'],note:'Synthetic notes for the design preview.'},
  {id:'server',title:'Home server',username:'SSH key',site:'server.null.example',kind:'sshKey',folder:'Personal',favourite:false,tags:['Home'],note:'Synthetic SSH key entry.'},
  {id:'reading',title:'Reading list',username:'Secure note',site:'',kind:'note',folder:'Personal',favourite:false,tags:['Reading'],note:'A synthetic reading list.'},
  {id:'calendar',title:'Shared calendar',username:'demo@null.example',site:'calendar.null.example',kind:'login',folder:'Work',favourite:false,tags:['Work'],note:'A synthetic calendar account.'},
];
let selected = 'mail';
let filter = 'all';
let query = '';
const list = document.querySelector('#item-list');
const detail = document.querySelector('#detail');
let toastTimer;
function toast(message) { const node = document.querySelector('#toast'); node.textContent=message; node.hidden=false; clearTimeout(toastTimer); toastTimer=setTimeout(()=>node.hidden=true,2500); }
function setState(state) { root.dataset.state=state; render(); }
function setFilter(value) { filter=value; root.dataset.view='list'; document.querySelector('#folder-filter').value=['all','Personal','Work','favourites'].includes(value)?value:'all'; render(); }
function filtered() { return items.filter(item => (filter==='all'||item.kind===filter||item.folder===filter||(filter==='favourites'&&item.favourite)||(filter==='keys'&&['apiKey','sshKey'].includes(item.kind))) && `${item.title} ${item.username} ${item.site} ${item.tags.join(' ')}`.toLowerCase().includes(query.toLowerCase())); }
function render() {
  document.querySelector('#total-count').textContent=items.length;
  document.querySelector('[data-filter="favourites"] .count').textContent=items.filter(item=>item.favourite).length;
  document.querySelector('#widget-total').textContent=items.length;
  document.querySelector('#widget-favourite-count').textContent=items.filter(item=>item.favourite).length;
  document.querySelector('#widget-note-count').textContent=items.filter(item=>item.kind==='note').length;
  document.querySelector('#widget-key-count').textContent=items.filter(item=>item.kind==='apiKey'||item.kind==='sshKey').length;
  document.querySelector('#home-pinned').innerHTML=items.filter(item=>item.favourite).slice(0,2).map(item=>`<button type="button" class="pinned-item" data-pin="${item.id}"><span class="avatar">${item.title.slice(0,1)}</span><span><strong>${escapeHtml(item.title)}</strong><small>${escapeHtml(item.username)}</small></span>${icon('diagonal')}</button>`).join('');
  document.querySelectorAll('[data-pin]').forEach(node=>node.onclick=()=>{selected=node.dataset.pin;filter='all';root.dataset.view='detail';render();});
  document.querySelectorAll('[data-filter]').forEach(node=>{if(node.dataset.filter===filter)node.setAttribute('aria-current','page');else node.removeAttribute('aria-current');});
  const shown = filtered();
  document.querySelector('#list-title').textContent=filter==='all'?'All items':filter==='favourites'?'Favourites':['Personal','Work'].includes(filter)?filter:{login:'Logins',note:'Secure notes',apiKey:'API keys',sshKey:'SSH keys',keys:'Keys',folders:'Folders'}[filter];
  document.querySelector('#list-count').textContent=`${shown.length} ${shown.length===1?'item':'items'}`;
  if(filter==='folders'&&root.dataset.state==='full'){document.querySelector('#list-count').textContent='2 folders';list.innerHTML=['Personal','Work'].map(folder=>`<button type="button" class="item" data-folder="${folder}"><span class="avatar">${icon('folder')}</span><span class="item-text"><span class="item-title">${folder}</span><span class="item-subtitle">${items.filter(item=>item.folder===folder).length} items</span></span></button>`).join('');list.querySelectorAll('[data-folder]').forEach(node=>node.onclick=()=>setFilter(node.dataset.folder));detail.innerHTML='<div class="empty-detail">Choose a folder to see its items.</div>';return;}
  if (root.dataset.state==='loading') { list.innerHTML=Array.from({length:5},()=>'<div class="item"><span class="avatar"></span><span class="item-text"><span class="skeleton"></span><span class="skeleton short"></span></span></div>').join(''); detail.innerHTML='<div class="state-panel"><h2>Opening your vault</h2><p>Your items will appear here.</p></div>'; return; }
  if (root.dataset.state==='error') { list.innerHTML='<div class="state-panel"><h2>Could not open items</h2><p>Your saved data has not changed. Close NULL and try again.</p><button type="button" class="primary" id="retry">Try again</button></div>'; detail.innerHTML=''; document.querySelector('#retry').onclick=()=>setState('full'); return; }
  if (root.dataset.state==='empty'||!shown.length) { list.innerHTML=`<div class="state-panel">${icon('key')}<h2>${query?'No matching items':'Your vault starts here'}</h2><p>${query?'Try another name, username, website, or tag.':'Add your first login or note. Keep everything available offline.'}</p><button type="button" class="primary" id="empty-add">${query?'Clear search':'New item'}</button></div>`; detail.innerHTML='<div class="empty-detail">Select an item to see its details.</div>'; document.querySelector('#empty-add').onclick=()=>{if(query){query='';document.querySelectorAll('input[type=search]').forEach(n=>n.value='');render();}else edit();}; return; }
  if (!shown.some(item=>item.id===selected)) selected=shown[0].id;
  list.innerHTML=shown.map(item=>`<button type="button" class="item" role="option" aria-selected="${item.id===selected}" data-id="${item.id}"><span class="avatar">${item.title.slice(0,1)}</span><span class="item-text"><span class="item-title">${escapeHtml(item.title)}</span><span class="item-subtitle">${escapeHtml(item.username)}</span></span>${item.favourite?icon('star','favourite'):''}</button>`).join('');
  list.querySelectorAll('[data-id]').forEach(node=>node.onclick=()=>{selected=node.dataset.id;root.dataset.view='detail';render();});
  const item=shown.find(item=>item.id===selected);
  detail.innerHTML=`<div class="detail-top"><button type="button" class="quiet mobile-back" id="back">${icon('back')}Items</button><div class="breadcrumb">${icon('folder')}${escapeHtml(item.folder)}</div><div class="detail-actions"><button type="button" class="quiet icon-button" id="favourite" aria-label="${item.favourite?'Remove from':'Add to'} favourites">${icon('star')}</button><button type="button" id="edit">Edit</button></div></div><div class="detail-title"><span class="avatar">${item.title.slice(0,1)}</span><div><h2>${escapeHtml(item.title)}</h2><p>${{login:'Login',note:'Secure note',apiKey:'API key',sshKey:'SSH key'}[item.kind]}</p></div></div><div class="field"><div class="field-content"><span class="field-label">${item.kind==='login'?'Username':'Item type'}</span><div class="field-value">${escapeHtml(item.username)}</div></div><button type="button" class="quiet icon-button" data-copy aria-label="Copy demo username">${icon('copy')}</button></div><div class="field"><div class="field-content"><span class="field-label">${item.kind==='note'?'Note preview':item.kind==='login'?'Password':'Key'}</span><div class="field-value secret" id="secret">••••••••••••••••</div></div><button type="button" class="quiet icon-button" id="reveal" aria-label="Reveal demo value">${icon('eye')}</button><button type="button" class="quiet icon-button" data-copy aria-label="Copy demo secret">${icon('copy')}</button></div>${item.site?`<div class="field"><div class="field-content"><span class="field-label">Website</span><div class="field-value">${escapeHtml(item.site)}</div></div></div>`:''}<div class="tags">${item.tags.map(tag=>`<span class="tag">${escapeHtml(tag)}</span>`).join('')}</div><h3>Notes</h3><p class="detail-note">${escapeHtml(item.note)}</p><div class="detail-footer">Available offline. Changes stay on this device.</div>`;
  document.querySelector('#back').onclick=()=>{root.dataset.view='list';};
  document.querySelector('#edit').onclick=()=>edit(item);
  document.querySelector('#favourite').onclick=()=>{item.favourite=!item.favourite;render();};
  document.querySelector('#reveal').onclick=()=>{const node=document.querySelector('#secret');const hidden=node.textContent.startsWith('•');node.textContent=hidden?'synthetic-demo-value':'••••••••••••••••';document.querySelector('#reveal').setAttribute('aria-label',hidden?'Hide demo value':'Reveal demo value');};
  document.querySelectorAll('[data-copy]').forEach(node=>node.onclick=()=>toast('Preview only. Nothing copied to your clipboard.'));
}
function edit(item) { root.dataset.state='full';root.dataset.view='edit';detail.innerHTML=`<div class="detail-top"><button type="button" class="quiet" id="cancel-top">${icon('back')}Cancel</button><span class="muted">Design preview</span></div><h2>${item?'Edit item':'New item'}</h2><form class="editor" id="editor"><label for="edit-title">Title</label><input id="edit-title" name="title" value="${escapeHtml(item?.title||'New demo note')}" readonly><label for="edit-type">Type</label><select id="edit-type" name="type"><option>Secure note</option><option>Login</option><option>API key</option><option>SSH key</option></select><label for="edit-note">Notes</label><textarea id="edit-note" name="note" readonly>Synthetic content for layout review.</textarea><label for="edit-folder">Folder</label><select id="edit-folder" name="folder"><option>Personal</option><option>Work</option><option>No folder</option></select><div class="editor-actions"><button type="button" id="cancel">Cancel</button><button type="submit" class="primary">${item?'Save demo':'Add demo'}</button></div></form>`; const cancel=()=>{root.dataset.view='detail';render();};document.querySelector('#cancel').onclick=cancel;document.querySelector('#cancel-top').onclick=cancel;document.querySelector('#editor').onsubmit=event=>{event.preventDefault();if(!item){const added={id:`demo-${items.length}`,title:'New demo note',username:'Secure note',kind:'note',folder:'Personal',favourite:false,tags:['Demo'],note:'Synthetic content for layout review.'};items.push(added);selected=added.id;filter='all';}root.dataset.view='detail';render();toast('Demo updated in memory. Nothing saved to disk.');}; }
document.querySelectorAll('[data-filter]').forEach(node=>node.onclick=()=>setFilter(node.dataset.filter));
document.querySelectorAll('input[type=search]').forEach(node=>node.oninput=()=>{query=node.value;document.querySelectorAll('input[type=search]').forEach(other=>other.value=query);render();});
document.querySelector('#folder-filter').onchange=event=>setFilter(event.target.value);
document.querySelector('#theme-toggle').onclick=()=>{root.dataset.mode=root.dataset.mode==='dark'?'light':'dark';};
document.querySelector('#lock').onclick=()=>setState('locked');
document.querySelector('#unlock-demo').onclick=()=>setState('full');
document.querySelector('#new-item').onclick=()=>edit();
document.querySelector('#mobile-new').onclick=()=>edit();
document.querySelector('#bottom-vault').onclick=()=>{setFilter('all');root.dataset.view='home';};
document.querySelector('#bottom-folders').onclick=()=>setFilter('folders');
document.querySelectorAll('[data-settings]').forEach(node=>node.onclick=()=>toast('Settings preview: lock after 5 minutes; cloud sync off.'));
document.querySelector('#widget-vault').onclick=()=>setFilter('all');
document.querySelector('#widget-favourites').onclick=()=>setFilter('favourites');
document.querySelector('#widget-notes').onclick=()=>setFilter('note');
document.querySelector('#widget-folders').onclick=()=>setFilter('folders');
document.querySelector('#widget-keys').onclick=()=>setFilter('keys');
document.querySelector('#home-see-all').onclick=()=>setFilter('favourites');
document.querySelector('#home-search').onclick=()=>{setFilter('all');document.querySelector('#phone-search').focus();};
document.addEventListener('keydown',event=>{if(root.dataset.state==='locked')return;if(event.ctrlKey||event.metaKey){if(event.key.toLowerCase()==='k'){event.preventDefault();document.querySelector(innerWidth<=800?'#phone-search':'#desktop-search').focus();}if(event.key.toLowerCase()==='l'){event.preventDefault();setState('locked');}if(event.key.toLowerCase()==='n'){event.preventDefault();edit();}}if(event.key==='Escape'){root.dataset.view='list';render();}});
render();
