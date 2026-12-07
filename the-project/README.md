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

Automatic deployment (GitHub Actions)

Every push to main runs .github/workflows/deploy.yaml: it builds the three images, tags them with the commit, pushes them to Docker Hub, points the GKE overlay at those tags and runs kubectl apply -k.

Each branch is its own environment:

1. main is deployed to the namespace project.
2. Any other branch is deployed to a namespace named after it (feature-login -> feature-login). Branch names are lowercased and characters other than letters, digits and - become -. Names that would clash with project, default, kube-*, gke-* or gmp-* are rejected.
3. Each environment has its own Postgres, volume, Ingress (its own load balancer and address) and CronJob, so each one costs money while it exists.
4. When a branch is deleted, .github/workflows/cleanup.yaml deletes its namespace. It only deletes namespaces that the deploy workflow labelled branch-environment=true, and never the main one. GitHub runs this workflow only from the copy on the default branch, so merge it to main first.

One-time setup:

- Google Cloud console > IAM & Admin > Service Accounts: create      `github-deployer` with the role Kubernetes Engine Developer. Open      it > Keys > Add key > JSON .
- Docker Hub > Account settings > Personal access tokens: create one with Read & Write.
- GitHub repository > Settings > Secrets and variables > Actions:
Secrets: `GCP_SA_KEY` , `DOCKERHUB_USERNAME`, `DOCKERHUB_TOKEN`, `DB_USER`, `DB_PASSWORD`
Variables: `GKE_CLUSTER` (the cluster name) and `GKE_LOCATION` (its region or zone)
- Commit and push. Watch the run under the repository's Actions tab.

The todo-app Deployment uses strategy: Recreate because its cache volume is ReadWriteOnce: the old pod stops before the new one starts, so there is a short gap during each deployment.

3.9 DBaaS vs DIY

Two ways to run the todo database on GKE are compared here:

DBaaS: Google Cloud SQL for PostgreSQL, run by Google.
DIY: what this repository does: Postgres in a StatefulSet with one replica and a PersistentVolumeClaim, configured through a ConfigMap and a Secret.
Overview
	DBaaS (Cloud SQL)	DIY (StatefulSet + PVC)
Work to initialise	Create the instance, set up networking and IAM, create database and user, connect the pods	Write a few manifests (already in k8s/base/); nothing outside the cluster
Cost to initialise	Instance billed for every second it runs, even when idle	No extra service fee. Pays for the pod's resources and the disk
Maintenance	Google patches, fails over (with HA) and grows storage	We update images, upgrade major versions, resize volumes, monitor disk and connections
Backups	Built in: automated, on demand, point-in-time recovery	None by default. We build them and must test them
Restore	A few console clicks, into a new instance	Depends on the method chosen; we write and rehearse the procedure
Control	Limited: supported extensions and settings only, no real superuser	Full: any extension, setting or version
Portability	Cloud SQL only exists on Google Cloud	Identical on k3d, on GKE and anywhere else
Required work and cost to initialise

DBaaS. The instance is created in the console in a few minutes: edition, Postgres version, region, size, high availability or not, storage. Most of the real work is connecting it:

Pods reach it either over a private IP (private services access in the VPC) or through the Cloud SQL Auth Proxy, usually as a sidecar container in the backend pod. The proxy needs a Google service account with the Cloud SQL Client role, bound to the pod with Workload Identity.
The database and user are created separately, and the password goes into the Kubernetes Secret as before.
The backend code does not change, because it already reads DB_HOST and the other settings from the environment.

The price is paid from the first minute. The instance is billed per second while it runs. High-availability instances (a standby in another zone) are charged at about double the CPU and memory rate, and storage, backups and network egress are billed on top. Google's own example for the smallest test instance (one shared CPU, 0.6 GB memory, 10 GB storage, no HA, no backups) is about $12 a month, and shared-core instances are not covered by the Cloud SQL SLA. A production-sized highly available instance costs many times that. Prices change, so check Google's pricing calculator before deciding.

DIY. The StatefulSet, headless Service, Secret and ConfigMap are about 100 lines of YAML, and everything stays inside the cluster: no extra IAM, no extra networking. The same manifests run on the k3d homelab and on GKE, so development matches production. There is no service fee. The cost is the CPU and memory the pod uses and the persistent disk behind it. The hidden cost is time: the basic setup is quick, but a production-grade one (replication, backups, monitoring) is a project of its own.

Maintenance

DBaaS. Google patches the operating system and Postgres minor versions in a maintenance window, grows storage automatically if enabled, runs health checks, and with HA fails over to the standby on its own. Monitoring and logs come built in. What is left for us: choosing the maintenance window, major version upgrades (guided, but still planned), query performance, connection limits and watching the bill.

DIY. Everything is ours:

Minor updates mean changing the image tag. With one replica, every restart (image update, node upgrade, eviction) is downtime until the pod is back. Major upgrades need pg_upgrade or a dump and restore.
Growing the disk means editing the PVC, which only works if the storage class allows expansion.
A persistent disk is tied to a zone, so the database pod can only run in that zone.
High availability means setting up replication and failover ourselves, or adopting a Postgres operator such as CloudNativePG, which brings its own complexity to learn and maintain.
We must monitor disk usage, connections, and vacuum behaviour ourselves.

In return we can use any extension, any configuration setting and any Postgres version.

Backups and how easy they are to use

DBaaS. Cloud SQL offers automated backups on a schedule, on-demand backups before risky changes, and point-in-time recovery. Backups are incremental, stored apart from the instance and restored into a new instance from the console. A final backup is also kept after the instance is deleted (30 days by default). It is the easiest option, and Google also runs integrity checks on the backups. A backup is still not the same as an export: for portability or a second line of defence, data can also be exported to Cloud Storage.

DIY. Nothing exists until we build it, and the options trade effort against safety:

pg_dump in a CronJob, uploaded to a Cloud Storage bucket. Simplest. A restore is a psql import. Data written since the last dump is lost, and large databases dump slowly.
Volume snapshots of the persistent disk (CSI VolumeSnapshots). Fast and cheap, and a restore creates a new PVC from the snapshot. The snapshot is crash-consistent, not a clean dump.
WAL archiving with a tool such as pgBackRest or WAL-G, or an operator that does it. Gives point-in-time recovery, like Cloud SQL, but is the most work to set up and operate.

Whatever the method, a backup must live outside the cluster, because deleting a namespace deletes its PersistentVolumeClaim and, by default, the disk behind it (the branch-environment cleanup workflow does exactly that). Backups also need monitoring, because a failed job is silent, and restores need to be rehearsed, because an untested backup is not a backup.

What this project does today

The database is DIY with one replica, and it currently has no backups at all. That is acceptable for disposable branch environments, but not for the project namespace if real data ever lives there.

Conclusion
- Branch environments: DIY. They are temporary, hold no important data, and a separate always-on Cloud SQL instance per branch would cost far more than the pod and disk.
- A production environment with real users: DBaaS, unless there is someone to own the database. Automated backups, point-in-time recovery, patching and failover are the hard parts of running a database, and the instance cost is usually smaller than the time they take.
- A reasonable middle path for this project: keep DIY, and add a CronJob that runs pg_dump to a Cloud Storage bucket, then move project to Cloud SQL if the data starts to matter.
