FROM nginx:1.27-alpine

LABEL org.opencontainers.image.title="Aishaa Hassan and Saja Salah CloudScale" \
      org.opencontainers.image.description="Cloud Computing and DevOps Project 2 web app"

COPY app/index.html /usr/share/nginx/html/index.html
COPY docker/startup.sh /usr/local/bin/project-startup
RUN chmod 0755 /usr/local/bin/project-startup

EXPOSE 80
ENTRYPOINT ["/usr/local/bin/project-startup"]
