
await Promise.all(['Regular','Medium','Semi Bold','Bold'].map(style=>figma.loadFontAsync({family:'Inter',style})));
const vars=Object.fromEntries((await figma.variables.getLocalVariablesAsync()).map(v=>[v.name,v]));const changed=[],created=[];
function paint(name){return figma.variables.setBoundVariableForPaint({type:'SOLID',color:{r:0,g:0,b:0}},'color',vars['color/'+name]);}
const iconSources={"BookOpen":"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"17\" height=\"17\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"#9aa99f\" stroke-width=\"1.75\" stroke-linecap=\"round\" stroke-linejoin=\"round\" class=\"lucide lucide-book-open\" aria-hidden=\"true\"><path d=\"M12 5v16\"></path><path d=\"M20.001 19A2 2 0 0022 17V5a2 2 0 00-1.999-2L16 3.002A5 5 0 0012 5a5 5 0 00-4-2H4a2 2 0 00-2 2v12a2 2 0 001.999 2H8a5 5 0 014 2 5 5 0 014-2z\"></path></svg>","Dumbbell":"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"17\" height=\"17\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"#9aa99f\" stroke-width=\"1.75\" stroke-linecap=\"round\" stroke-linejoin=\"round\" class=\"lucide lucide-dumbbell\" aria-hidden=\"true\"><path d=\"M17.596 12.768a2 2 0 1 0 2.829-2.829l-1.768-1.767a2 2 0 0 0 2.828-2.829l-2.828-2.828a2 2 0 0 0-2.829 2.828l-1.767-1.768a2 2 0 1 0-2.829 2.829z\"></path><path d=\"m2.5 21.5 1.4-1.4\"></path><path d=\"m20.1 3.9 1.4-1.4\"></path><path d=\"M5.343 21.485a2 2 0 1 0 2.829-2.828l1.767 1.768a2 2 0 1 0 2.829-2.829l-6.364-6.364a2 2 0 1 0-2.829 2.829l1.768 1.767a2 2 0 0 0-2.828 2.829z\"></path><path d=\"m9.6 14.4 4.8-4.8\"></path></svg>"};
const mark=await figma.getNodeByIdAsync('20:3044');
const navOrder=['Question Bank','Mock Interviews','Coach','Study Sessions','Report Card','Resume Builder','Books','Practice tools'];
const activeMap={questions:'Question Bank',mocks:'Mock Interviews',sessions:'Study Sessions',report:'Report Card',resumes:'Resume Builder',coach:'Coach',books:'Books',tools:'Practice tools'};
const originals=figma.currentPage.children.filter(n=>n.type==='COMPONENT'&&n.name.startsWith('Sidebar / '));
for(const c of originals){
 const nav=c.children.find(n=>n.name==='Primary navigation');const template=nav.children.find(n=>n.name==='Navigate / Mock Interviews');
 for(const name of ['Coach','Books','Practice tools']){
  if(nav.children.some(n=>n.name==='Navigate / '+name))continue;
  const row=template.clone();nav.appendChild(row);row.name='Navigate / '+name;
  const t=row.children.find(n=>n.type==='TEXT');t.characters=name;t.name=name;
  row.children.filter(n=>n!==t).forEach(n=>n.remove());
  const icon=name==='Coach'?mark.createInstance():figma.createNodeFromSvg(iconSources[name==='Books'?'BookOpen':'Dumbbell']);row.insertChild(0,icon);icon.name=name==='Coach'?'Coach mark':'Icon/'+(name==='Books'?'BookOpen':'Dumbbell');icon.resize(name==='Coach'?24:17,name==='Coach'?24:17);created.push(row.id,...row.findAll(()=>true).map(n=>n.id));
 }
 navOrder.forEach((name,i)=>nav.insertChild(i,nav.children.find(n=>n.name==='Navigate / '+name)));changed.push(nav.id);
}
for(const key of ['coach','books','tools']){const c=originals[0].clone();c.name='Sidebar / '+key;c.x=-400;c.y=8000+Object.keys(activeMap).indexOf(key)*1000;created.push(c.id,...c.findAll(()=>true).map(n=>n.id));}
const masters=figma.currentPage.children.filter(n=>n.type==='COMPONENT'&&n.name.startsWith('Sidebar / '));
for(const c of masters){const selected=activeMap[c.name.split(' / ')[1]];const nav=c.children.find(n=>n.name==='Primary navigation');
 for(const row of nav.children){const on=row.name==='Navigate / '+selected;row.fills=on?[paint('brand-soft')]:[];const t=row.children.find(n=>n.type==='TEXT');t.fontSize=14;t.fills=[paint(on?'brand':'ink')];t.fontName={family:'Inter',style:on?'Semi Bold':'Regular'};for(const icon of row.children.filter(n=>n.type==='FRAME'))for(const v of icon.findAll(n=>n.type==='VECTOR')){if(Array.isArray(v.strokes)&&v.strokes.length)v.strokes=[paint(on?'brand':'muted')];}changed.push(row.id,t.id);}
}
for(const id of ['3:4','3:10']){const c=await figma.getNodeByIdAsync(id);c.fills=[paint('brand')];for(const t of c.findAllWithCriteria({types:['TEXT']}))t.fills=[paint('page')];changed.push(c.id);}
const theme=await figma.variables.getVariableCollectionByIdAsync('VariableCollectionId:2:2');const report=figma.variables.createVariable('color/report',theme,'COLOR');report.setValueForMode('2:0',{r:27/255,g:45/255,b:35/255});report.setValueForMode('2:1',{r:232/255,g:240/255,b:235/255});vars['color/report']=report;
for(const f of figma.currentPage.children.filter(n=>n.type==='FRAME'&&n.name.includes(' / '))){for(const n of f.findAll(n=>n.type==='FRAME'&&n.name==='Readiness')){n.fills=[paint('report')];changed.push(n.id);}for(const n of f.findAll(n=>n.type==='FRAME'&&n.name==='Question content')){for(const t of n.children.filter(x=>x.type==='TEXT')){t.fontSize=t===n.children[0]?15:13;t.lineHeight={unit:'PIXELS',value:t===n.children[0]?23.25:20};t.textAutoResize='HEIGHT';changed.push(t.id);}}}
const c=figma.createComponent();c.name='Action/Start a Mock Interview';c.layoutMode='HORIZONTAL';c.resize(248,44);c.itemSpacing=8;c.paddingLeft=c.paddingRight=20;c.counterAxisAlignItems='CENTER';c.primaryAxisAlignItems='CENTER';c.cornerRadius=8;c.fills=[paint('brand')];c.x=-700;c.y=7500;const im=mark.createInstance();c.appendChild(im);im.resize(20,20);const t=figma.createText();c.appendChild(t);t.fontName={family:'Inter',style:'Semi Bold'};t.fontSize=14;t.lineHeight={unit:'PIXELS',value:22};t.characters='Start a Mock Interview';t.fills=[paint('page')];created.push(c.id,im.id,t.id);
const old=await figma.getNodeByIdAsync('6:1493');const p=old.parent;const index=p.children.indexOf(old);const n=c.createInstance();p.insertChild(index,n);await n.setReactionsAsync([{trigger:{type:'ON_CLICK'},actions:[{type:'NODE',destinationId:'4:1140',navigation:'NAVIGATE',transition:null,resetScrollPosition:true}]}]);old.remove();created.push(n.id);
return {createdNodeIds:created,mutatedNodeIds:changed,sidebarMasters:masters.map(n=>({id:n.id,name:n.name})),coachMark:mark.id,mockButton:n.id,reportVariable:report.id};
