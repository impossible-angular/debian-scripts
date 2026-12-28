# Scripts to Install Apps on Debian

## This project is currently under active development, moving to debian-uplift

## Install

Run under root

```bash
apt update; 
apt install -y git;
git clone https://github.com/impossible-angular/debian-scripts.git;
cd ./debian-scripts;
find . -type f -name '*.sh' -exec chmod 744 {} +
./index.sh;
```

