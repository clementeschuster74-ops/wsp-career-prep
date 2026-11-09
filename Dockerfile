# Base images are pinned by digest, so a moved tag cannot change the production image; a Dependabot
# docker update (or `docker buildx imagetools inspect <tag>`) refreshes them.
FROM node:22-bookworm-slim@sha256:5ec23b7c622b00547753bc6ffd78085dd868a68aeb41c8e0a1418f033e13d96d AS node
FROM node AS frontend-build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --include=dev
COPY . .
# Students don't get the reviewers' demo-progress menu (src/components/sidebar/DemoMenu.tsx)
ENV VITE_HIDE_DEMO=true
RUN npm run build && npm run build:single && npm run build:api

FROM python:3.12-slim-bookworm@sha256:935c3c5b12357a7e10caa9c1e6ca5692344d97cf229832ef584be2cec9fc03df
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
# The one public frontend snapshot also supplies the private renderer's assets.
COPY resume-builder/app/ ./runtime/resume/
COPY resume-builder/embedded.css resume-builder/embedded.mjs ./runtime/resume/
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
