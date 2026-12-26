#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

REGION="ap-south-1"
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
REGISTRY="${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com"
TAG="v0.1.0"

services=(
  adservice
  cartservice
  checkoutservice
  currencyservice
  emailservice
  frontend
  productcatalogservice
  recommendationservice
  shippingservice
)

# Verify all repositories exist before starting any builds.
for service in "${services[@]}"; do
  aws ecr describe-repositories \
    --region "$REGION" \
    --repository-names "k8s-incident-agent/$service" \
    >/dev/null
done

aws ecr get-login-password --region "$REGION" |
  docker login --username AWS --password-stdin "$REGISTRY"

for service in "${services[@]}"; do
  repository="k8s-incident-agent/$service"
  image="$REGISTRY/$repository:$TAG"

  # Allows rerunning after a partial failure without overwriting immutable tags.
  published_tag="$(aws ecr list-images \
    --region "$REGION" \
    --repository-name "$repository" \
    --filter tagStatus=TAGGED \
    --query "imageIds[?imageTag=='${TAG}'].imageTag" \
    --output text)"

  if [[ "$published_tag" == "$TAG" ]]; then
    echo "Already published: $image"
    continue
  fi

  context="src/$service"

  # Cart's Dockerfile is inside its nested src directory.
  if [[ "$service" == "cartservice" ]]; then
    context="src/cartservice/src"
  fi

  echo "Building: $service"
  docker build \
    --platform linux/amd64 \
    -t "$image" \
    "$context"

  echo "Pushing: $image"
  docker push "$image"
done

echo "All nine service images are published."
