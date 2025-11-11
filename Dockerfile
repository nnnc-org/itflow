# build exists so we don't need to store the tar.gz in the final image
FROM alpine:3.21 AS build

ARG ITFLOW_VERSION="25.11"
ARG ITFLOW_REPO="github.com/itflow-org/itflow"

WORKDIR /src
ADD https://${ITFLOW_REPO}/archive/refs/tags/v${ITFLOW_VERSION}.tar.gz /
RUN tar -xzf /v${ITFLOW_VERSION}.tar.gz -C /src

FROM alpine:3.21

ARG ITFLOW_VERSION="25.11"
ARG ITFLOW_REPO="github.com/itflow-org/itflow"

LABEL dockerfile.version="v${ITFLOW_VERSION}"

# Set up ENVs that will be utilized in compose file.
ENV TZ=Etc/UTC
ENV ITFLOW_NAME=ITFlow
ENV ITFLOW_URL=demo.itflow.org
ENV ITFLOW_HTTPS=FALSE
ENV ITFLOW_PORT=8443

# apache2 log levels: emerg, alert, crit, error, warn, notice, info, debug
ENV ITFLOW_LOG_LEVEL=warn
ENV ITFLOW_DB_HOST=itflow-db
ENV ITFLOW_DB_PASS=null

# Set timezone from TZ ENV
RUN ln -snf /usr/share/zoneinfo/$TZ /etc/localtime && echo $TZ > /etc/timezone

# PREREQS: php php-intl php-mysqli php-imap php-curl libapache2-mod-php mariadb-server git -y
# Upgrade, then install prereqs.
RUN apk update && apk upgrade && \
    apk add \
    rsync\
    git\
    apache2\
    php84\
    whois\
    bind-tools\
    mariadb-client\
    tzdata && \
    # Install & enable php extensions
    apk add \
    php84-intl\
    php84-mysqli\
    php84-curl\
    php84-imap\
    php84-pecl-mailparse\
    php84-gd\
    php84-mbstring\
    php84-ctype\
    php84-session\
    php84-posix\
    php84-zip && \
    # Install PHP into Apache
    apk add \
    php84-apache2


# Edit php.ini file & forward request and error logs to docker log collector & Create Symlink to PHP from PHP84
RUN sed -i 's/upload_max_filesize = 2M/upload_max_filesize = 500M/g' /etc/php84/php.ini && \
    sed -i 's/post_max_size = 8M/post_max_size = 500M/g' /etc/php84/php.ini && \
    sed -i 's/max_execution_time = 30/max_execution_time = 300/g' /etc/php84/php.ini && \
    ln -sf /dev/stdout /var/log/apache2/access.log && ln -sf /dev/stderr /var/log/apache2/error.log && \
    rm -rf /var/www/localhost/htdocs/index.html && \
    ln -s /usr/bin/php84 /usr/bin/php

# Create crontab entries
RUN echo "0       1       *       *       *       /usr/bin/php84 /var/www/localhost/htdocs/cron/cron.php" >> /etc/crontabs/apache && \
    echo "*       *       *       *       *       /usr/bin/php84 /var/www/localhost/htdocs/cron/ticket_email_parser.php" >> /etc/crontabs/apache && \
    echo "*       *       *       *       *       /usr/bin/php84 /var/www/localhost/htdocs/cron/mail_queue.php" >> /etc/crontabs/apache && \
    echo "0       2       *       *       *       /usr/bin/php84 /var/www/localhost/htdocs/cron/certificate_refresher.php" >> /etc/crontabs/apache && \
    echo "0       3       *       *       *       /usr/bin/php84 /var/www/localhost/htdocs/cron/domain_refresher.php" >> /etc/crontabs/apache

COPY --from=build /src/itflow-${ITFLOW_VERSION} /itflow
# Set permissions
RUN chown -R apache:apache /itflow && \
    find /itflow -type d -exec chmod 775 {} \; && \
    find /itflow -type f -exec chmod 664 {} \;

# Set the work dir to the git repo.
WORKDIR /var/www/localhost/htdocs

# Entrypoint
COPY entrypoint.sh /usr/bin/
RUN chmod +x /usr/bin/entrypoint.sh
ENTRYPOINT [ "entrypoint.sh" ]

# Expose the apache port
EXPOSE $ITFLOW_PORT

# Start the httpd service and have logs appear in stdout
CMD [ "httpd", "-D", "FOREGROUND" ]
