FROM postgres:17
ENV PGHOST=postgres PGUSER=postgres PGPASSWORD=dev PGDATABASE=postgres
COPY *.sql /seed/
CMD ["sh", "-c", "for f in /seed/*.sql; do psql -v ON_ERROR_STOP=1 -q -f \"$f\" || exit 1; done"]
