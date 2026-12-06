# the project (todo app + todo-backend + Postgres + hourly CronJob)

The Kubernetes manifests use Kustomize:

    k8s/base/                 everything shared (Deployments, Services, StatefulSet, CronJob, Ingress,
                              and the ConfigMaps, which are generated in kustomization.yaml)
    k8s/overlays/local/       the k3d homelab: images imported into the cluster
    k8s/overlays/gke/         Google Kubernetes Engine: Artifact Registry images, load balancer annotations,
                              the crash-test endpoint turned off

The database password is not in git. Each overlay creates the Secret from `db-credentials.env`
(git-ignored). Copy `db-credentials.env.example` to `db-credentials.env` and set a real password.

Preview what an overlay produces before applying it:

    kubectl kustomize k8s/overlays/gke

## Local (k3d)

    docker build -t todo-app:4.2 .
    docker build -t todo-backend:1.3 ./backend
    docker build -t todo-cron:1.0 ./job
    k3d image import todo-app:4.2 todo-backend:1.3 todo-cron:1.0 -c <your-cluster-name>
    kubectl apply -k k8s/overlays/local

## Google Kubernetes Engine

The overlay pulls these images, so they must already be pushed (and public, or see the note below):

    olatomiwa17/todoapp:4.2
    olatomiwa17/todo-backend:1.3
    olatomiwa17/todoo-cron:1.0

1. In the Google Cloud console, pick a project with billing enabled and enable the Kubernetes Engine API
   (the console offers to when you open the page).
2. Kubernetes Engine > Create cluster. An Autopilot cluster is the least work.
3. Open Cloud Shell (the terminal icon in the console). It already has gcloud, kubectl and kustomize.
   Get this project folder in there (clone the repo, or upload it with the Cloud Shell Editor).
4. Create `k8s/overlays/gke/db-credentials.env` from the `.example` file next to it and set a real password.
5. Connect kubectl: on the cluster's page in the console, click Connect and run the command it shows.
6. Preview, then deploy:

       kubectl kustomize k8s/overlays/gke
       kubectl apply -k k8s/overlays/gke


When you are done, delete the cluster and the Ingress' load balancer so nothing keeps billing.
