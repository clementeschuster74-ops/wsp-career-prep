
await Promise.all(['Regular','Medium','Semi Bold','Bold'].map(style=>figma.loadFontAsync({family:'Inter',style})));
const changed=[];const mark=n=>{changed.push(n.id);return n};
const updates={'4:1323':'Investment Banking · Full Interview · Adaptive · 30–45 min','6:1417':'The Three Financial Statements','7:1733':'No base resumes yet','7:1734':'Upload a PDF or DOCX above, or start a new resume.','4:1739':'The Three Financial Statements','4:1742':'Accrual Accounting Principles','4:1745':'Depreciation, Capex & Intangibles','4:1748':'Working Capital Line Items'};
for(const[id,value]of Object.entries(updates)){const n=await figma.getNodeByIdAsync(id);n.characters=value;mark(n);}
const topics=['Accounting  12','EV / Equity Value / Capital Structure  8','Valuation  12','M&A  10','Financial Modeling / Excel Logic  8','Corporate Finance / Markets  21','Behavioral / Practical Judgment  8','LBO / Sponsors  7','Brainteasers  7','Industry / Deal Judgment  14'];
const sf=await figma.getNodeByIdAsync('4:1616');const chips=sf.findAll(x=>x.type==='INSTANCE'&&x.name==='TopicChip');for(let i=0;i<chips.length;i++){const n=chips[i];const p=Object.keys(n.componentProperties).find(k=>n.componentProperties[k].type==='TEXT');n.setProperties({[p]:topics[i]});const t=n.findOne(x=>x.type==='TEXT');n.resize(t.width+24,34);mark(n);}
for(const root of figma.currentPage.children.filter(x=>x.type==='FRAME'&&x.name.includes(' / '))){for(const n of root.findAll(x=>x.type==='INSTANCE'&&x.name==='SearchField'&&!x.id.startsWith('I'))){const t=n.findOne(x=>x.type==='TEXT');if(t&&!t.characters.toLowerCase().startsWith('search')){const icon=n.findOne(x=>x.name==='Icon/Search');if(icon){icon.visible=false;mark(icon);}}}}
async function link(id,dest){const n=await figma.getNodeByIdAsync(id);await n.setReactionsAsync([{trigger:{type:'ON_CLICK'},actions:[{type:'NODE',destinationId:dest,navigation:'NAVIGATE',transition:null,resetScrollPosition:true}]}]);mark(n);}
await link('6:1434','4:1616');await link('4:1702','4:1423');for(const id of ['4:1738','4:1741','4:1744','4:1747'])await link(id,'4:1750');
return {mutatedNodeIds:changed,count:changed.length};
