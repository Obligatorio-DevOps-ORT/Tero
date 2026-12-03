output "endpoint" {
  description = "Host del nodo primario de Redis (sin puerto)"
  value       = aws_elasticache_replication_group.this.primary_endpoint_address
}

output "port" {
  description = "Puerto de Redis"
  value       = aws_elasticache_replication_group.this.port
}

output "url" {
  description = "URL con TLS (rediss://) para RETAIL_CHECKOUT_PERSISTENCE_REDIS_URL de checkout"
  value       = "rediss://${aws_elasticache_replication_group.this.primary_endpoint_address}:${aws_elasticache_replication_group.this.port}"
}
