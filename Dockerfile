FROM node:22-bookworm-slim AS node
FROM python:3.12-slim-bookworm
COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
 && ln -s /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1 PLAYWRIGHT_BROWSERS_PATH=/ms-playwright
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --include=dev
COPY runtime/resume/requirements.txt runtime/resume/package.json runtime/resume/package-lock.json ./runtime/resume/
RUN python -m pip install --no-cache-dir -r runtime/resume/requirements.txt \
 && cd runtime/resume && npm ci --include=dev && npx playwright install --with-deps chromium
COPY runtime/coach/package.json runtime/coach/package-lock.json ./runtime/coach/
RUN cd runtime/coach && npm ci --omit=dev
COPY . .
# The one public frontend snapshot also supplies the private renderer's assets.
COPY resume-builder/app/ ./runtime/resume/
COPY resume-builder/embedded.css resume-builder/embedded.mjs ./runtime/resume/
RUN npm run build && npm run build:single && npm run build:api \
 && mkdir -p runtime/coach/dist && cp coach/index.html runtime/coach/dist/index.html \
 && useradd --create-home --uid 10001 app \
 && mkdir -p runtime/resume/tmp && chown -R app:app /app
USER app
RUN node runtime/resume/scripts/verify-renderer.mjs \
 && python runtime/resume/check-bind.py \
 && node runtime/resume/check-packaged.mjs \
 && node runtime/coach/scripts/check-small-instance.mjs
EXPOSE 10000
CMD ["python", "scripts/start-workspace.py"]
