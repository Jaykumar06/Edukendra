# ─────────────────────────────────────────────
#  EduKendra — Multi-Stage Dockerfile
#  Stage 1: Build  |  Stage 2: Production
# ─────────────────────────────────────────────

# ── STAGE 1: BUILD ────────────────────────────
FROM node:20-alpine AS builder

LABEL maintainer="devops@edukendra.com"

# Build arguments for traceability
ARG BUILD_DATE
ARG VCS_REF
ARG VERSION

WORKDIR /app

# Copy dependency manifests first (layer caching)
COPY package*.json ./

# Install ALL deps (including devDependencies for build)
RUN npm ci --frozen-lockfile

# Copy source code
COPY . .

# Build the production bundle
RUN npm run build


# ── STAGE 2: PRODUCTION ───────────────────────
FROM node:20-alpine AS production

# OCI image labels
LABEL org.opencontainers.image.title="EduKendra" \
      org.opencontainers.image.description="Smart Exam Preparation Platform" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.revision="${VCS_REF}" \
      org.opencontainers.image.version="${VERSION}"

# Security: create non-root user
RUN addgroup -g 1001 -S nodegroup && \
    adduser  -u 1001 -S nodeuser -G nodegroup

WORKDIR /app

# Copy only production dependencies manifest
COPY package*.json ./

# Install production-only deps
RUN npm ci --frozen-lockfile --only=production && \
    npm cache clean --force

# Copy built artifacts from builder stage
COPY --from=builder --chown=nodeuser:nodegroup /app/dist ./dist
COPY --from=builder --chown=nodeuser:nodegroup /app/public ./public

# Switch to non-root user
USER nodeuser

# Expose application port
EXPOSE 3000

# Health check
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
  CMD wget --no-verbose --tries=1 --spider http://localhost:3000/health || exit 1

# Start the application
CMD ["node", "dist/server.js"]
