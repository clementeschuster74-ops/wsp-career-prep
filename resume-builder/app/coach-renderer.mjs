// Both Coach surfaces share optional formatting assets; editing needs neither.
let loading;
export function loadCoachRichText() {
  if (loading) return loading;
  const css = document.createElement('link');
  css.rel = 'stylesheet'; css.href = './assets/katex-0.16.47/katex.min.css';
  const styles = new Promise((resolve, reject) => { css.onload = resolve; css.onerror = reject; });
  document.head.append(css);
  loading = Promise.all([import('./coach-rich-text.bundle.js'), styles])
    .then(([module]) => module.renderCoachRichText)
    .catch(error => { css.remove(); loading = null; throw error; });
  return loading;
}
