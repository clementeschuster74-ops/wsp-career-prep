FROM node:22-bookworm-slim AS node
FROM node AS frontend-build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --include=dev
COPY . .
# The demo-progress menu is for reviewing the prototype, not for students.
ENV VITE_HIDE_DEMO=true
# Then the Coach server's question file (generated, not tracked) and the Coach's page without its
# embedded fonts and images.
RUN npm run build && npm run build:single && npm run build:api \
 && node scripts/build-embedded.mjs questions && node scripts/split-coach.mjs

FROM python:3.12-slim-bookworm
COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
 && ln -s /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1 PLAYWRIGHT_BROWSERS_PATH=/ms-playwright
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev
COPY runtime/resume/requirements.txt runtime/resume/package.json runtime/resume/package-lock.json ./runtime/resume/
COPY resume-builder/requirements.txt ./resume-builder/
RUN python -m pip install --no-cache-dir -r runtime/resume/requirements.txt -r resume-builder/requirements.txt \
 && cd runtime/resume && npm ci --include=dev && npx playwright install --with-deps chromium
COPY . .
COPY --from=frontend-build /app/dist/ ./dist/
COPY --from=frontend-build /app/dist-api/ ./dist-api/
COPY --from=frontend-build ["/app/WSP Interview Prep.html", "/app/WSP Interview Prep.html"]
COPY --from=frontend-build /app/.coach/ ./.coach/
COPY --from=frontend-build /app/runtime/coach/src/data/questions.json ./runtime/coach/src/data/
# The SuperDoc engine (not tracked) out of the Resume runtime's installed package, then the Brotli
# copies of the app's and the modules' text files: made here, never while serving. The one public
# frontend snapshot also supplies the private renderer's assets.
RUN node scripts/build-embedded.mjs engine && node scripts/brotli-copies.mjs \
 && cp -R resume-builder/app/. resume-builder/embedded.css resume-builder/embedded.mjs runtime/resume/
RUN mkdir -p runtime/coach/dist && cp coach/index.html runtime/coach/dist/index.html \
 && useradd --create-home --uid 10001 app \
 && mkdir -p runtime/resume/tmp && chown -R app:app /app
USER app
RUN node runtime/resume/scripts/verify-renderer.mjs \
 && python runtime/resume/check-bind.py \
 && node runtime/resume/check-packaged.mjs \
 && node runtime/coach/scripts/check-small-instance.mjs
EXPOSE 10000
CMD ["python", "scripts/start-workspace.py"]
