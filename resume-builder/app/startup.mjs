const status = document.getElementById("startup-status");
const shell = document.getElementById("app-shell");
const retry = document.getElementById("startup-retry");
const recovery = document.getElementById("startup-recovery");
recovery.hidden = true;
retry.form.addEventListener("submit", event => { event.preventDefault(); location.reload(); });
let startupFailed = false;
const failed = () => {
  startupFailed = true;
  shell.removeAttribute("aria-busy");
  document.getElementById("startup-title").textContent = "Resume Builder could not open";
  document.getElementById("startup-message").textContent = "The editor could not finish loading. Please try again.";
  document.getElementById("startup-message").hidden = false;
  recovery.hidden = false;
  recovery.open = true;
  status.setAttribute("role", "alert");
  status.querySelector(".startup-skeleton").hidden = true;
};
const timeout = setTimeout(failed, 20000);
try {
  const { init } = await import("./app.js");
  const openInitialView = await init();
  // Keep the real layout measurable while fonts and preview sizing settle.
  await document.fonts.ready;
  // A background tab runs no animation frames; don't let that hold startup.
  await new Promise(resolve => { requestAnimationFrame(resolve); setTimeout(resolve, 100); });
  if (!startupFailed) {
    shell.inert = false;
    shell.removeAttribute("aria-busy");
    openInitialView?.();
    status.hidden = true;
  }
} catch (error) {
  console.error("Resume Builder startup failed", error);
  failed();
} finally {
  clearTimeout(timeout);
}
