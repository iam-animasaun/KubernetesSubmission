# Build and Deploy

npm init -y

npm install pg

docker build -t pingpong:2.1 .

**Login**
`docker login`

**Tag image**
`docker tag pingpong:2.1 olatomiwa17/pingpong:2.1`

**Push image**
`docker push olatomiwa17/pingpong:2.1`

kubectl apply -f `manifests/`
