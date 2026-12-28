import models.io.upbound.dev.meta.v1alpha1 as metav1alpha1

# Unit tests for Platform XRD.
# Philosophy: test Platform API behavior, not child stack internals.

_ready = {
    conditions = [
        {type = "Ready", status = "True"}
        {type = "Synced", status = "True"}
    ]
}

_items = [
    # Default Auto Mode cluster is composed immediately; stacks wait for cluster Ready.
    metav1alpha1.CompositionTest {
        metadata.name = "minimal-renders-auto-cluster-only"
        spec = {
            compositionPath = "apis/platforms/composition.yaml"
            xrdPath = "apis/platforms/definition.yaml"
            timeoutSeconds = 180
            validate = False
            xr = {
                apiVersion = "aws.hops.ops.com.ai/v1alpha1"
                kind = "Platform"
                metadata.name = "dev"
                spec = {
                    clusterName = "dev"
                    region = "us-east-1"
                    accountId = "123456789012"
                    cluster = {
                        subnetSelector.matchLabels = {
                            "hops.ops.com.ai/network" = "dev"
                            "hops.ops.com.ai/tier" = "private"
                        }
                    }
                    config = {
                        gitops.repository.org = "my-org"
                        dns.clusterIssuer.email = "admin@example.com"
                    }
                }
            }
            assertResources = [
                {
                    apiVersion = "aws.hops.ops.com.ai/v1alpha1"
                    kind = "AutoEKSCluster"
                    metadata.name = "dev"
                    spec = {
                        clusterName = "dev"
                        region = "us-east-1"
                        accountId = "123456789012"
                        version = "1.35"
                    }
                }
            ]
        }
    }

    # Karpenter mode composes EKSCluster instead of AutoEKSCluster.
    metav1alpha1.CompositionTest {
        metadata.name = "karpenter-renders-ekscluster"
        spec = {
            compositionPath = "apis/platforms/composition.yaml"
            xrdPath = "apis/platforms/definition.yaml"
            timeoutSeconds = 180
            validate = False
            xr = {
                apiVersion = "aws.hops.ops.com.ai/v1alpha1"
                kind = "Platform"
                metadata.name = "apps"
                spec = {
                    clusterName = "apps"
                    region = "us-east-2"
                    accountId = "123456789012"
                    cluster = {
                        type = "karpenter"
                        version = "1.35"
                        subnetIds = ["subnet-a", "subnet-b"]
                    }
                    config = {
                        gitops.repository.org = "hops-ops"
                        dns.clusterIssuer.email = "admin@example.com"
                    }
                }
            }
            assertResources = [
                {
                    apiVersion = "aws.hops.ops.com.ai/v1alpha1"
                    kind = "EKSCluster"
                    metadata.name = "apps"
                    spec = {
                        clusterName = "apps"
                        region = "us-east-2"
                        version = "1.35"
                    }
                }
            ]
        }
    }

    # After Auto Mode cluster is Ready, core stacks render.
    metav1alpha1.CompositionTest {
        metadata.name = "auto-core-stacks-after-cluster-ready"
        spec = {
            compositionPath = "apis/platforms/composition.yaml"
            xrdPath = "apis/platforms/definition.yaml"
            timeoutSeconds = 180
            validate = False
            xr = {
                apiVersion = "aws.hops.ops.com.ai/v1alpha1"
                kind = "Platform"
                metadata.name = "dev"
                spec = {
                    clusterName = "dev"
                    region = "us-east-1"
                    accountId = "123456789012"
                    config = {
                        gitops.repository.org = "my-org"
                        dns = {
                            clusterIssuer.email = "admin@example.com"
                            certManager.enabled = False
                        }
                    }
                }
            }
            observedResources = [
                {
                    apiVersion = "aws.hops.ops.com.ai/v1alpha1"
                    kind = "AutoEKSCluster"
                    metadata = {
                        name = "dev"
                        annotations = {"crossplane.io/composition-resource-name" = "cluster"}
                    }
                    status = _ready
                }
                {
                    apiVersion = "hops.ops.com.ai/v1alpha1"
                    kind = "CertStack"
                    metadata = {
                        name = "dev-cert"
                        annotations = {"crossplane.io/composition-resource-name" = "cert"}
                    }
                    status = _ready
                }
            ]
            assertResources = [
                {
                    apiVersion = "aws.hops.ops.com.ai/v1alpha1"
                    kind = "CrossplaneStack"
                    metadata.name = "dev-crossplane"
                    spec.clusterName = "dev"
                }
                {
                    apiVersion = "hops.ops.com.ai/v1alpha1"
                    kind = "CertStack"
                    metadata.name = "dev-cert"
                    spec.clusterName = "dev"
                }
                {
                    apiVersion = "hops.ops.com.ai/v1alpha1"
                    kind = "SecretStack"
                    metadata.name = "dev-secret"
                    spec = {
                        clusterName = "dev"
                        backend = "aws"
                        aws.region = "us-east-1"
                    }
                }
                {
                    apiVersion = "aws.hops.ops.com.ai/v1alpha1"
                    kind = "DNSStack"
                    metadata.name = "dev-dns"
                    spec.clusterName = "dev"
                }
                {
                    apiVersion = "hops.ops.com.ai/v1alpha1"
                    kind = "GitopsStack"
                    metadata.name = "dev-gitops"
                    spec = {
                        clusterName = "dev"
                        repository.org = "my-org"
                    }
                }
            ]
        }
    }

    # Karpenter platforms enable LBC by default once the cluster is Ready.
    metav1alpha1.CompositionTest {
        metadata.name = "karpenter-enables-lbc-after-cluster-ready"
        spec = {
            compositionPath = "apis/platforms/composition.yaml"
            xrdPath = "apis/platforms/definition.yaml"
            timeoutSeconds = 180
            validate = False
            xr = {
                apiVersion = "aws.hops.ops.com.ai/v1alpha1"
                kind = "Platform"
                metadata.name = "apps"
                spec = {
                    clusterName = "apps"
                    region = "us-east-2"
                    accountId = "123456789012"
                    cluster.type = "karpenter"
                    config = {
                        gitops.repository.org = "hops-ops"
                        dns.certManager.enabled = False
                        dns.clusterIssuer.email = "admin@example.com"
                    }
                }
            }
            observedResources = [
                {
                    apiVersion = "aws.hops.ops.com.ai/v1alpha1"
                    kind = "EKSCluster"
                    metadata = {
                        name = "apps"
                        annotations = {"crossplane.io/composition-resource-name" = "cluster"}
                    }
                    status = _ready
                }
            ]
            assertResources = [
                {
                    apiVersion = "aws.hops.ops.com.ai/v1alpha1"
                    kind = "LBCStack"
                    metadata.name = "apps-lbc"
                    spec = {
                        clusterName = "apps"
                        aws.region = "us-east-2"
                    }
                }
            ]
        }
    }

    # Optional stacks stay off unless enabled; disabling GitOps skips the GitopsStack.
    metav1alpha1.CompositionTest {
        metadata.name = "disable-gitops-skips-gitops-stack"
        spec = {
            compositionPath = "apis/platforms/composition.yaml"
            xrdPath = "apis/platforms/definition.yaml"
            timeoutSeconds = 180
            validate = False
            xr = {
                apiVersion = "aws.hops.ops.com.ai/v1alpha1"
                kind = "Platform"
                metadata.name = "dev"
                spec = {
                    clusterName = "dev"
                    region = "us-east-1"
                    accountId = "123456789012"
                    config = {
                        gitops.enabled = False
                        dns.certManager.enabled = False
                    }
                }
            }
            observedResources = [
                {
                    apiVersion = "aws.hops.ops.com.ai/v1alpha1"
                    kind = "AutoEKSCluster"
                    metadata = {
                        name = "dev"
                        annotations = {"crossplane.io/composition-resource-name" = "cluster"}
                    }
                    status = _ready
                }
            ]
            assertResources = [
                {
                    apiVersion = "aws.hops.ops.com.ai/v1alpha1"
                    kind = "CrossplaneStack"
                    metadata.name = "dev-crossplane"
                }
            ]
        }
    }
]
items = _items
