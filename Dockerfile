# Build stage: installs every dependency, including the Nest CLI and the
# TypeScript compiler, and compiles the service into dist/. Only dist/ is
# copied into the image below.
FROM node:22-alpine AS build

WORKDIR /home/app

COPY app/package*.json .

RUN npm ci

# The Nest configuration, the TypeScript configuration and app/src are copied
# below, so a node_modules or dist directory in a local checkout cannot replace
# the clean install above.
COPY app/nest-cli.json app/tsconfig*.json ./
COPY app/src ./src

RUN npm run build

# Production dependencies only, installed from the lockfile. Only node_modules
# is copied into the image below, so the project's package-lock.json and the
# npm cache stay out of it.
FROM node:22-alpine AS deps

WORKDIR /home/app

COPY app/package*.json .

RUN npm ci --omit=dev

FROM node:22-alpine

LABEL org.opencontainers.image.source="https://github.com/pyx-industries/pyx-identity-resolver"

# Set environment variables
ENV OBJECT_STORAGE_URL=http://minio:9000
ENV OBJECT_STORAGE_ROOT_USER=minioadmin
ENV OBJECT_STORAGE_ROOT_PASSWORD=minioadmin
ENV OBJECT_STORAGE_PATH_STYLE=true

WORKDIR /home

COPY version.json .

WORKDIR /home/app

# package.json stays because operators run one of its scripts in this image:
# yarn migrate:v4, which runs the compiled dist/migration/v4-cli.js.
COPY app/package.json .

COPY --from=deps /home/app/node_modules ./node_modules

COPY --from=build /home/app/dist ./dist

EXPOSE 3000

CMD ["node", "dist/main"]