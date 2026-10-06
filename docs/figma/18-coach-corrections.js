
await Promise.all(['Regular','Medium','Semi Bold','Bold'].map(style=>figma.loadFontAsync({family:'Inter',style})));
const created=[],mutated=[],removed=[];
const vars=Object.fromEntries((await figma.variables.getLocalVariablesAsync()).map(v=>[v.name,v]));
function paint(name,hex){return figma.variables.setBoundVariableForPaint({type:'SOLID',color:{r:parseInt(hex.slice(0,2),16)/255,g:parseInt(hex.slice(2,4),16)/255,b:parseInt(hex.slice(4,6),16)/255}},'color',vars['color/'+name]);}
const get=id=>figma.getNodeByIdAsync(id);
const val=n=>n.type==='INSTANCE'?Object.values(n.componentProperties).find(p=>p.type==='TEXT')?.value:undefined;
async function link(n,id,overlay=false){await n.setReactionsAsync([{trigger:{type:'ON_CLICK'},actions:[id==='CLOSE'?{type:'CLOSE'}:{type:'NODE',destinationId:id,navigation:overlay?'OVERLAY':'NAVIGATE',transition:null,resetScrollPosition:true}]}]);mutated.push(n.id);}
const ghost=await get('3:8');
function button(p,label){const n=ghost.createInstance();p.appendChild(n);n.setProperties({[Object.keys(n.componentProperties).find(k=>n.componentProperties[k].type==='TEXT')]:label});n.resize(220,36);created.push(n.id);return n;}
for(const id of ['27:6254','24:5029']){const hist=await get(id);if(!hist.children.some(n=>val(n)==='Clear conversations')){const b=button(hist,'Clear conversations');hist.insertChild(hist.children.length-1,b);}if(!hist.children.some(n=>val(n)==='Coach settings'))await link(button(hist,'Coach settings'),'25:5401',true);mutated.push(id);}
(await get('22:4085')).resize(1144,900);mutated.push('22:4085');
const books=await get('23:4195');for(const t of books.findAllWithCriteria({types:['TEXT']}))if(t.characters==='Books'&&t.parent.name.startsWith('Navigate /')){t.fontSize=14;t.lineHeight={unit:'PIXELS',value:22};mutated.push(t.id);}
const library=books.findOne(n=>n.name==='Book library');library.fills=[paint('page','101614')];mutated.push(library.id);
for(const id of ['23:4311','23:4444']){const f=await get(id);const hint=f.findOne(n=>n.name==='Passage tools');hint.paddingTop=hint.paddingBottom=4;for(const t of hint.children){t.lineHeight={unit:'PIXELS',value:16};mutated.push(t.id);}mutated.push(hint.id);
const toolbar=f.findOne(n=>n.name==='Page and zoom controls');for(const b of toolbar.children.filter(n=>n.type==='INSTANCE')){b.resize(['‹','›','−','+'].includes(val(b))?44:val(b)==='1'?56:64,40);mutated.push(b.id);}
const dock=f.findOne(n=>n.name==='Reader tools');if(dock){dock.resize(340,58);dock.x=430;mutated.push(dock.id);}
if(id==='23:4444'){const c=f.findOne(n=>n.name==='Coach passage discussion');await link(c.children.find(n=>val(n)==='Close'),'23:4311');}}
await(await get('22:3645')).setReactionsAsync([]);mutated.push('22:3645');
const working=await get('24:4646');const originalStop=working.findOne(n=>n.name==='Stop response');if(originalStop.parent.type==='INSTANCE'){const detached=originalStop.parent.detachInstance();mutated.push(detached.id);}const stop=working.findOne(n=>n.name==='Stop response');for(const v of [...stop.children])v.visible=false;const square=figma.createRectangle();stop.appendChild(square);square.resize(12,12);square.cornerRadius=2;square.fills=[paint('ink','d7e0da')];created.push(square.id);await link(stop,'24:4489');
for(const f of figma.currentPage.children.filter(n=>n.type==='FRAME'&&n.name.startsWith('Coach / ')))for(const n of f.findAll(n=>n.name==='Send (disabled)')){await n.setReactionsAsync([]);mutated.push(n.id);}
const access=await get('25:5401');await link(await get('25:5404'),'CLOSE');
for(const t of [...access.children].filter(n=>n.type==='TEXT'&&n.characters.startsWith('Enable '))){const ix=access.children.indexOf(t);const row=figma.createAutoLayout('HORIZONTAL',{name:t.characters+' checkbox',itemSpacing:12});access.insertChild(ix,row);row.fills=[];row.counterAxisAlignItems='CENTER';const rect=figma.createRectangle();row.appendChild(rect);rect.resize(18,18);rect.cornerRadius=4;rect.fills=[paint('brand','a0e6bc')];row.appendChild(t);created.push(row.id,rect.id);mutated.push(t.id);}
const settings=await get('26:6237');const nav=await get('26:6349');nav.resize(238,nav.height);const general=await get('26:6358');general.resize(650,general.height);for(const c of general.children.filter(n=>n.type==='FRAME')){c.resize(650,c.height);for(const t of c.children.filter(n=>n.type==='TEXT')){t.resize(602,t.height);t.textAutoResize='HEIGHT';mutated.push(t.id);}mutated.push(c.id);}mutated.push(nav.id,general.id);
const progress=await get('26:5691');progress.children.find(n=>n.name==='Embedded module').counterAxisAlignItems='CENTER';mutated.push(progress.id);
const mock=await get('4:947');for(const c of mock.findAll(n=>n.type==='FRAME'&&['Always-Asked Questions You Haven’t Tried','First Round','Technical Screen','Superday','Behavioral & Fit','Technical Deep Dive'].includes(n.name))){c.fills=[paint('card','18221c')];c.strokes=[paint('card-border','2b3730')];mutated.push(c.id);}
return {createdNodeIds:created,mutatedNodeIds:mutated,removedNodeIds:removed};
