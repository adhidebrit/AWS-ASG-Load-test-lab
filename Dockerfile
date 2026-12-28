FROM httpd:alpine

ENV DURATION=600 CONCURRENCY=5

CMD ["sh", "-c", "exec ab -r -t \"$DURATION\" -n 1000000 -c \"$CONCURRENCY\" \"$ALB_URL/load\""]