# AWS EBS CSI Driver is an EKS-managed add-on, not a Helm release here.
# Its Pod Identity configuration is scoped to the controller's ServiceAccount.
resource "aws_eks_addon" "ebs_csi" {
  cluster_name = module.eks.cluster_name
  addon_name   = "aws-ebs-csi-driver"

  pod_identity_association {
    service_account = "ebs-csi-controller-sa"
    role_arn        = aws_iam_role.ebs_csi.arn
  }

  depends_on = [aws_iam_role_policy_attachment.ebs_csi]
}
