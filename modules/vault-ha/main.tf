# =============================================================================
# Vault HA Module — HashiCorp Vault on EKS via Helm
# Raft Integrated Storage, AWS KMS auto-unseal, TLS, Injector
# =============================================================================

# ---------------------------------------------------------------------------
# Data sources — connect to EKS cluster
# ---------------------------------------------------------------------------
data "aws_eks_cluster" "this" {
  name = var.eks_cluster_name
}

data "aws_eks_cluster_auth" "this" {
  name = var.eks_cluster_name
}

# ---------------------------------------------------------------------------
# Kubernetes & Helm providers (configured for this module)
# ---------------------------------------------------------------------------
provider "kubernetes" {
  host                   = data.aws_eks_cluster.this.endpoint
  cluster_ca_certificate = base64decode(data.aws_eks_cluster.this.certificate_authority[0].data)
  token                  = data.aws_eks_cluster_auth.this.token
}

provider "helm" {
  kubernetes {
    host                   = data.aws_eks_cluster.this.endpoint
    cluster_ca_certificate = base64decode(data.aws_eks_cluster.this.certificate_authority[0].data)
    token                  = data.aws_eks_cluster_auth.this.token
  }
}

# ---------------------------------------------------------------------------
# Namespace
# ---------------------------------------------------------------------------
resource "kubernetes_namespace" "vault" {
  metadata {
    name = var.vault_namespace

    labels = {
      "app.kubernetes.io/managed-by"            = "terraform"
      "pod-security.kubernetes.io/enforce"       = "baseline"
      "pod-security.kubernetes.io/audit"         = "restricted"
      "pod-security.kubernetes.io/warn"          = "restricted"
    }
  }
}

# ---------------------------------------------------------------------------
# Helm Release — HashiCorp Vault
# ---------------------------------------------------------------------------
resource "helm_release" "vault" {
  name       = "vault"
  repository = "https://helm.releases.hashicorp.com"
  chart      = "vault"
  version    = var.helm_chart_version
  namespace  = kubernetes_namespace.vault.metadata[0].name

  values = [
    templatefile("${path.module}/values.yaml", {
      vault_image_tag     = var.vault_image_tag
      replicas            = var.replicas
      kms_key_id          = var.kms_key_id
      region              = var.region
      vault_irsa_role_arn = var.vault_irsa_role_arn
      storage_class       = var.storage_class
      storage_size        = var.storage_size
    })
  ]

  timeout = 600

  depends_on = [kubernetes_namespace.vault]
}
