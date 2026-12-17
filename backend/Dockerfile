FROM node:22-bookworm-slim
WORKDIR /app
COPY package.json package-lock.json ./
COPY prisma ./prisma
# Al instalar se ejecuta "prisma generate", que solo necesita que exista la variable
RUN DATABASE_URL=mysql://generar npm ci --omit=dev
COPY src ./src
EXPOSE 3000
CMD ["node", "src/app.js"]
