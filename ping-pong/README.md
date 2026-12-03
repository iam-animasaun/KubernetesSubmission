# Build and Deploy

npm init -y

npm install pg

docker build -t pingpong:2.2 .

**Login**
`docker login`

**Tag image**
`docker tag pingpong:2.2 olatomiwa17/pingpong:2.2`

**Push image**
`docker push olatomiwa17/pingpong:2.2`

### Apply in this order
kubectl apply -f `manifests/healthcheckpolicy.yaml`

kubectl apply -f `manifests/httproute.yaml`

kubectl apply -f `manifests/deployment.yaml` 

kubectl apply -f `manifests/`
