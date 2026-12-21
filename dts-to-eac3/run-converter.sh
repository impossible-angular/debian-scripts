docker build -t dts-to-eac3 .

# Test on a real file (mounts the folder containing movie.mkv)
docker run --rm \
  --user "$(id -u):$(id -g)" \
  -v "/srv/tmp:/media:rw" \
  dts-to-eac3 "/media/Terminator - Dark Fate (2019).mkv"