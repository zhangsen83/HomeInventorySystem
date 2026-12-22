FROM node:24-slim AS build
WORKDIR /app
COPY package*.json ./
RUN npm ci
COPY tsconfig.json ./
COPY src ./src
RUN npm run build

FROM node:24-slim
WORKDIR /app
ENV NODE_ENV=production
COPY package*.json ./
RUN npm ci --omit=dev
COPY --from=build /app/dist ./dist
# Files copied from a NAS share can arrive unreadable to the node user.
RUN chmod -R a+rX /app
USER node
EXPOSE 3000
CMD ["node", "dist/server.js"]
