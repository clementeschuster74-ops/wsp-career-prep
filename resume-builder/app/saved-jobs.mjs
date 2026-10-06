export const SAVED_JOBS_KEY = "wsp-resume-saved-jobs:v1";
export const MAX_SAVED_JOBS = 100;

export function jobFields(value) {
  if (!value || typeof value !== "object") throw new Error("This job could not be read.");
  const job = {};
  for (const [field, limit, label] of [["role", 200, "job title"], ["company", 200, "company"], ["jobText", 30000, "job description"]]) {
    if (typeof value[field] !== "string" || !value[field].trim() || value[field].length > limit) throw new Error(`Enter a ${label} of up to ${limit.toLocaleString()} characters.`);
    job[field] = value[field].trim();
  }
  if (job.jobText.length < 30) throw new Error("Include the responsibilities and requirements in the job description.");
  if (value.url) {
    const url = new URL(value.url);
    if (url.protocol !== "https:" || !(/^[a-z0-9-]+\.wd[0-9]+\.myworkdayjobs\.com$/.test(url.hostname) || ["job-boards.greenhouse.io", "jobs.lever.co", "jobs.ashbyhq.com", "morganstanley.tal.net", "higher.gs.com", "jobs.ubs.com", "www.ubs.com", "jobs.citi.com", "careers.bankofamerica.com", "www.morganstanley.com", "www.jpmorganchase.com", "careers.jpmorgan.com", "jpmc.fa.oraclecloud.com", "search.jobs.barclays", "jobs.barclays", "careers.db.com", "evercore.tal.net", "www.evercore.com", "mkleinandcompany.com", "www.mkleinandcompany.com", "www.greenhill.com", "www.mizuhogroup.com", "www.centerviewpartners.com", "centerviewpartners.com", "www.pjtpartners.com", "ftpartners.com", "boards.greenhouse.io", "www.lazard.com", "icbpjb.fa.ocs.oraclecloud.com", "qatalyst.com", "www.qatalyst.com", "www.ardeapartners.com", "www.rothschildandco.com", "www.moelis.com", "pwpartners.com", "liontree.com", "raine.com", "www.goldmansachs.com"].includes(url.hostname)) || url.username || url.password || url.port || url.href.length > 4000) throw new Error("The original job posting link is invalid.");
    if (typeof value.location !== "string" || value.location.length > 300 || !["ib", "pe"].includes(value.firmType)) throw new Error("The job posting details are invalid.");
    Object.assign(job, { url: url.href, location: value.location, firmType: value.firmType });
  }
  return job;
}

export function readSavedJobs(storage) {
  const text = storage.getItem(SAVED_JOBS_KEY);
  if (text === null) return [];
  try {
    const data = JSON.parse(text);
    if (data?.version !== 1 || !Array.isArray(data.jobs) || data.jobs.length > MAX_SAVED_JOBS) throw new Error();
    const ids = new Set();
    return data.jobs.map(value => {
      if (typeof value.id !== "string" || !value.id || value.id.length > 100 || ids.has(value.id) || typeof value.updatedAt !== "string" || value.updatedAt.length > 40 || !Number.isFinite(Date.parse(value.updatedAt))) throw new Error();
      ids.add(value.id);
      return { ...jobFields(value), id: value.id, updatedAt: value.updatedAt };
    });
  } catch {
    throw new Error("Saved jobs could not be opened. Your stored jobs have been kept. Reload the page to try again.");
  }
}

export async function saveJob(storage, value, { id = "", locks = globalThis.navigator?.locks } = {}) {
  const fields = jobFields(value);
  if (!locks?.request) throw new Error("This browser could not save the job safely. Open the app in a current browser and try again.");
  return locks.request(`${SAVED_JOBS_KEY}:write`, { mode: "exclusive" }, () => {
    const jobs = readSavedJobs(storage);
    const existing = id ? jobs.find(job => job.id === id) : jobs.find(job => job.role === fields.role && job.company === fields.company && job.jobText === fields.jobText);
    if (id && !existing) throw new Error("This saved job changed in another window. Choose it again from the job list.");
    if (!existing && jobs.length >= MAX_SAVED_JOBS) throw new Error(`You have ${MAX_SAVED_JOBS} saved jobs. Use an existing job to tailor this resume.`);
    const job = { ...fields, id: existing?.id || crypto.randomUUID(), updatedAt: new Date().toISOString() };
    const next = [job, ...jobs.filter(item => item.id !== job.id)];
    try { storage.setItem(SAVED_JOBS_KEY, JSON.stringify({ version: 1, jobs: next })); }
    catch { throw new Error("The job could not be saved in this browser. Your details are still here. Free some browser storage and try again."); }
    return job;
  });
}
