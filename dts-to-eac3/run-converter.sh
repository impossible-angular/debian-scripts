#docker build --no-cache -t dts-to-eac3 .
docker build -t dts-to-eac3 .

# Test on a real file (mounts the folder containing movie.mkv)
docker run --rm \
  --user "$(id -u):$(id -g)" \
  -v "/srv/tmp:/media:rw" \
  dts-to-eac3 "/media/$1" "$2"

#docker run --rm \
#  --user "$(id -u):$(id -g)" \
#  --entrypoint ffprobe \
#  -v "/srv/tmp:/media:ro" \
#  dts-to-eac3 \
#  -v error -show_format -show_streams -of json "/media/$1"