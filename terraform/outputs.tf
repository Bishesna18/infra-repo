output "vpc_id" {
  description = "ID of the created VPC"
  value       = aws_vpc.main.id
}

output "subnet_id" {
  description = "ID of the public subnet"
  value       = aws_subnet.public.id
}

output "ec2_public_ip" {
  description = "Public IP address of the EC2 instance"
  value       = aws_instance.server.public_ip
}

output "ssh_command" {
  description = "SSH command to connect from the project folder"
  value       = "ssh -i terraform-aws-key ubuntu@${aws_instance.server.public_ip}"
}
