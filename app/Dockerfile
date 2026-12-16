FROM node:22-alpine
WORKDIR /srv
COPY server.js .
ENV NODE_ENV=production PORT=8080
USER 1000
EXPOSE 8080
CMD ["node", "server.js"]
