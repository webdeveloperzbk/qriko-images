ARG NGINX_VER=1.31.11

FROM nginx:${NGINX_VER}-alpine3.24

RUN rm /etc/nginx/conf.d/default.conf

COPY nginx.conf /etc/nginx/nginx.conf
COPY conf.d/ /etc/nginx/conf.d/
COPY snippets/ /etc/nginx/snippets/

EXPOSE 443/tcp 443/udp
