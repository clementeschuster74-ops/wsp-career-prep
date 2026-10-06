/**
 * createVariableCollection
 *
 * Creates a new Figma variable collection with the specified name and modes.
 * If `modeNames` has more than one entry, the first mode is renamed from
 * Figma's default "Mode 1" to the first name, and additional modes are added.
 *
 * @param {string} name - The display name of the collection (e.g. "Color", "Spacing").
 * @param {string[]} modeNames - Ordered list of mode names (e.g. ["Light", "Dark"] or ["Value"]).
 * @returns {Promise<{
 *   collection: VariableCollection,
 *   modeIds: Record<string, string>
 * }>}
 *   `modeIds` maps each mode name to its modeId string.
 */
async function createVariableCollection(name, modeNames) {
  if (!modeNames || modeNames.length === 0) {
    throw new Error('createVariableCollection: modeNames must have at least one entry.')
  }

  // Create the collection — Figma always creates it with one mode named "Mode 1".
  const collection = figma.variables.createVariableCollection(name)

  // modeIds accumulator
  const modeIds = {}

  // Rename the default first mode
  const defaultMode = collection.modes[0]
  collection.renameMode(defaultMode.modeId, modeNames[0])
  modeIds[modeNames[0]] = defaultMode.modeId

  // Add additional modes
  for (let i = 1; i < modeNames.length; i++) {
    const newModeId = collection.addMode(modeNames[i])
    modeIds[modeNames[i]] = newModeId
  }

  return { collection, modeIds }
}

const page=figma.currentPage; page.name='Laptop screens';
const createdNodeIds=[];
const existing=await figma.variables.getLocalVariableCollectionsAsync();
if(existing.length) throw new Error('Foundations already exist; inspect before retry');
const {collection,modeIds}=await createVariableCollection('WSP theme',['Dark','Light']);
const primitives=await createVariableCollection('WSP primitives',['Value']);
const colorTokens={
'page':['#0f1216','#ffffff'], 'surface':['#1b2025','#ffffff'], 'sidebar':['#15191e','#ffffff'],
'ink-strong':['#f2f4f6','#0f1318'], 'ink':['#d9dde2','#1f242b'], 'muted':['#9aa1a8','#65717a'],
'card':['#181c21','#fcfcfc'], 'card-border':['#303840','#e7e7e7'], 'tab':['#262b31','#e9ecf0'],
'row':['#1d2227','#f5f8f8'], 'brand':['#73ffab','#12734a'], 'on-ink':['#0f1318','#ffffff'],
'error':['#f1a09a','#a72f28'], 'paper':['#ffffff','#ffffff'], 'paper-ink':['#15191e','#15191e']
};
const rgb=h=>({r:parseInt(h.slice(1,3),16)/255,g:parseInt(h.slice(3,5),16)/255,b:parseInt(h.slice(5,7),16)/255});
const variables={};
for(const [name,values] of Object.entries(colorTokens)){
const variable=figma.variables.createVariable('color/'+name,collection,'COLOR');
variable.scopes=name.includes('border')?['STROKE_COLOR']:name.includes('ink')||name==='muted'||name==='error'?['TEXT_FILL']:['FRAME_FILL','SHAPE_FILL','TEXT_FILL','STROKE_COLOR'];
variable.setVariableCodeSyntax('WEB','var(--color-'+name+')');
for(let i=0;i<2;i++){
const primitive=figma.variables.createVariable(name+'/'+['dark','light'][i],primitives.collection,'COLOR'); primitive.scopes=[];
primitive.setVariableCodeSyntax('WEB','var(--color-'+name+')'); primitive.setValueForMode(primitives.modeIds.Value,rgb(values[i]));
variable.setValueForMode(modeIds[['Dark','Light'][i]],{type:'VARIABLE_ALIAS',id:primitive.id});
}
variables[name]=variable.id;
}
for(const value of [4,8,12,16,20,24,32,40]){
const variable=figma.variables.createVariable('spacing/'+value,collection,'FLOAT'); variable.scopes=['GAP']; variable.setVariableCodeSyntax('WEB','var(--space-'+value+')');
for(const mode of Object.values(modeIds))variable.setValueForMode(mode,value); variables['space'+value]=variable.id;
}
for(const value of [8,12,16]){
const variable=figma.variables.createVariable('radius/'+value,collection,'FLOAT'); variable.scopes=['CORNER_RADIUS']; variable.setVariableCodeSyntax('WEB','var(--radius-'+value+')');
for(const mode of Object.values(modeIds))variable.setValueForMode(mode,value); variables['radius'+value]=variable.id;
}
await Promise.all(['Regular','Medium','Semi Bold','Bold'].map(style=>figma.loadFontAsync({family:'Inter',style})));
const styles={};
for(const [name,size,weight,line] of [['Title',28,'Semi Bold',36],['Heading',18,'Semi Bold',26],['Body',14,'Regular',22],['Label',14,'Medium',20],['Small',12,'Regular',18],['Document',12,'Regular',17]]){
const s=figma.createTextStyle();s.name='WSP/'+name;s.fontName={family:'Inter',style:weight};s.fontSize=size;s.lineHeight={unit:'PIXELS',value:line};styles[name]=s.id;
}
return {createdNodeIds,mutatedNodeIds:[page.id],page:page.id,collection:collection.id,modeIds,variables,styles};
