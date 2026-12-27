# E2E Test for Platform (Karpenter on Fargate)
# ====================================
# Stands up a full development Platform on the persistent hops-test network
# and tears it down, including the composed EKSCluster and core stacks.
#
# Prerequisites:
# 1. tests/e2etest-platform-karpenter/secrets/aws-creds
# 2. tests/e2etest-platform-karpenter/secrets/github-creds
# 3. Persistent hops-test network subnet IDs in env/
# 4. Run: make e2e

import base64
import file
import datetime
import math
import models.io.upbound.dev.meta.v1alpha1 as metav1alpha1

_creds = file.read("secrets/aws-creds")
_base64_creds = base64.encode(_creds)
_github_creds = file.read("secrets/github-creds")
_base64_github_creds = base64.encode(_github_creds)

_now = str(int(math.floor(datetime.ticks())))
_test_name = "e2e-plat-karp-" + _now
_namespace = "default"
_region = file.read("env/AWS_REGION").strip()
_account_id = file.read("env/AWS_ACCOUNT_ID").strip()
_admin_role_arn = file.read("env/ADMIN_ROLE_ARN").strip()
_private_subnet_ids = [
    file.read("env/PRIVATE_SUBNET_ID_A").strip()
    file.read("env/PRIVATE_SUBNET_ID_B").strip()
]

_items = [
    metav1alpha1.E2ETest {
        metadata.name = "platform-karpenter"
        spec = {
            crossplane.autoUpgrade.channel = "Rapid"
            defaultConditions = ["Ready"]
            timeoutSeconds = 7200
            cleanupTimeoutSeconds = 3600
            skipDelete = False
            extraResources = [
                {
                    apiVersion = "v1"
                    kind = "Secret"
                    metadata = {name = "aws-creds", namespace = _namespace}
                    data.creds = _base64_creds
                }
                {
                    apiVersion = "aws.m.upbound.io/v1beta1"
                    kind = "ProviderConfig"
                    metadata = {name = "default", namespace = _namespace}
                    spec.credentials = {
                        source = "Secret"
                        secretRef = {namespace = _namespace, name = "aws-creds", key = "creds"}
                    }
                }
                {
                    apiVersion = "kubernetes.m.crossplane.io/v1alpha1"
                    kind = "ProviderConfig"
                    metadata = {name = "default", namespace = "default"}
                    spec.credentials.source = "InjectedIdentity"
                }
                {
                    apiVersion = "pkg.crossplane.io/v1beta1"
                    kind = "DeploymentRuntimeConfig"
                    metadata.name = "crossplane-contrib-provider-kubernetes"
                    spec.serviceAccountTemplate.metadata.name = "crossplane-contrib-provider-kubernetes"
                }
                {
                    apiVersion = "v1"
                    kind = "ServiceAccount"
                    metadata = {name = "crossplane-contrib-provider-kubernetes", namespace = "crossplane-system"}
                }
                {
                    apiVersion = "rbac.authorization.k8s.io/v1"
                    kind = "ClusterRoleBinding"
                    metadata.name = "crossplane-contrib-provider-kubernetes-admin"
                    roleRef = {apiGroup = "rbac.authorization.k8s.io", kind = "ClusterRole", name = "cluster-admin"}
                    subjects = [{kind = "ServiceAccount", name = "crossplane-contrib-provider-kubernetes", namespace = "crossplane-system"}]
                }
                {
                    apiVersion = "pkg.crossplane.io/v1"
                    kind = "Provider"
                    metadata.name = "crossplane-contrib-provider-kubernetes"
                    spec = {
                        package = "xpkg.crossplane.io/crossplane-contrib/provider-kubernetes:v1.2.0"
                        runtimeConfigRef.name = "crossplane-contrib-provider-kubernetes"
                    }
                }
                {
                    apiVersion = "helm.m.crossplane.io/v1beta1"
                    kind = "ProviderConfig"
                    metadata = {name = "default", namespace = "default"}
                    spec.credentials.source = "InjectedIdentity"
                }
                {
                    apiVersion = "v1"
                    kind = "Secret"
                    metadata = {name = "github-creds", namespace = "default"}
                    data.creds = _base64_github_creds
                }
                {
                    apiVersion = "github.m.upbound.io/v1beta1"
                    kind = "ProviderConfig"
                    metadata = {name = "default", namespace = "default"}
                    spec.credentials = {
                        source = "Secret"
                        secretRef = {namespace = "default", name = "github-creds", key = "creds"}
                    }
                }
            ]
            manifests = [
                {
                    apiVersion = "aws.hops.ops.com.ai/v1alpha1"
                    kind = "Platform"
                    metadata = {name = _test_name, namespace = _namespace}
                    spec = {
                        clusterName = _test_name
                        region = _region
                        accountId = _account_id
                        providerConfigRef = {name = "default", kind = "ProviderConfig"}
                        tags = {"e2etest" = "true", "test-run" = _now}
                        cluster = {
                            type = "karpenter"
                            version = "1.35"
                            subnetIds = _private_subnet_ids
                            adminRoleArn = _admin_role_arn
                            publicAccess = True
                            oidc.enabled = True
                            fargate = {
                                enabled = True
                                profileName = "a-bootstrap"
                                subnetIds = [_private_subnet_ids[0]]
                            }
                        }
                        config = {
                            gitops.repository = {
                                org = "hops-ops"
                                name = _test_name + "-gitops"
                                allowDelete = True
                            }
                            dns = {
                                domains = [{name = _test_name + ".e2e.hops.ops.com.ai"}]
                                clusterIssuer.email = "e2e@hops.ops.com.ai"
                            }
                        }
                    }
                }
            ]
        }
    }
]
items = _items
