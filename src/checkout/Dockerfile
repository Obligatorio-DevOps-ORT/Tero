# syntax=docker/dockerfile:1

# ---------- Etapa 1: build ----------
# Tiene TODO (incluidos TypeScript y el CLI de Nest) para compilar .ts -> .js
FROM node:22-alpine AS build
WORKDIR /app
# Primero solo los manifiestos y el Yarn 4 del repo (.yarn/releases):
# Docker cachea la instalación mientras no cambien las dependencias
COPY package.json yarn.lock .yarnrc.yml ./
COPY .yarn/releases ./.yarn/releases
# --immutable = instalación reproducible: falla si yarn.lock no coincide con package.json
RUN yarn install --immutable
COPY tsconfig.json tsconfig.build.json nest-cli.json ./
COPY src ./src
RUN yarn build

# ---------- Etapa 2: dependencias de producción ----------
# Instalación limpia SIN devDependencies (sin typescript, @nestjs/cli ni @types)
FROM node:22-alpine AS deps
WORKDIR /app
COPY package.json yarn.lock .yarnrc.yml ./
COPY .yarn/releases ./.yarn/releases
RUN yarn workspaces focus --production && yarn cache clean --all

# ---------- Etapa 3: runtime ----------
FROM node:22-alpine
# Aplica los parches de seguridad de Alpine que la imagen base todavía no trae
# (Trivy image, S3-06): igual que el apt-get upgrade de cart.
RUN apk upgrade --no-cache
ENV NODE_ENV=production PORT=8080
WORKDIR /app
COPY --from=deps  --chown=node:node /app/node_modules ./node_modules
COPY --from=build --chown=node:node /app/dist ./dist
COPY --chown=node:node package.json ./
# Usuario no-root que ya trae la imagen oficial de Node
# La imagen final solo corre "node dist/...": npm, npx y corepack no se usan
# y traen sus propias dependencias con vulnerabilidades (Trivy image, S3-06).
RUN rm -rf /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/corepack \
           /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack
USER node
EXPOSE 8080
# node directo (no "yarn serve:prod") para que reciba las señales de parada
CMD ["node", "dist/main.js"]
