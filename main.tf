
#VPC dedié pour l'architecture avec cache
resource "aws_vpc" "cache_vpc" {
  cidr_block = "10.1.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support = true

  tags = {
    Name = "cache-architecture-vpc"
  }
}

#Sous-réseau pour la couche web
resource "aws_subnet" "web_a" {
  vpc_id = aws_vpc.cache_vpc.id
  cidr_block = "10.1.1.0/24"
  availability_zone = "us-east-1a"
  map_public_ip_on_launch = true

  tags = {
    Name = "web-subnet-a"
    Tier = "Web"
  }
}

resource "aws_subnet" "web_b" {
  vpc_id = aws_vpc.cache_vpc.id
  cidr_block = "10.1.2.0/24"
  availability_zone = "us-east-1b"
  map_public_ip_on_launch = true

  tags = {
    Name = "web-subnet-b"
    Tier = "Web"
  }
}

#Sous-réseaux pour la couche Cache
resource "aws_subnet" "cache_a" {
  vpc_id = aws_vpc.cache_vpc.id
  cidr_block = "10.1.3.0/24"
  availability_zone = "us-east-1a"

  tags = {
    Name = "cache-subnet-a"
    Tier = "Cache"
  }
}

resource "aws_subnet" "cache_b" {
  vpc_id = aws_vpc.cache_vpc.id
  cidr_block = "10.1.4.0/24"
  availability_zone = "us-east-1b"

  tags = {
    Name = "cache-subnet-b"
    Tier = "Cache"
  }
}

#Sous réseaux pour la base de données
resource "aws_subnet" "db_a" {
  vpc_id = aws_vpc.cache_vpc.id
  cidr_block = "10.1.5.0/24"
  availability_zone = "us-east-1a"

  tags = {
    Name = "db-subnet-a"
    Tier = "Database"
  }
}

resource "aws_subnet" "db_b" {
  vpc_id = aws_vpc.cache_vpc.id
  cidr_block = "10.1.6.0/24"
  availability_zone = "us-east-1b"

  tags = {
    Name = "db-subnet-b"
    Tier = "Database"
  }
}

#Internet Gateway
resource "aws_internet_gateway" "cache_igw" {
  vpc_id = aws_vpc.cache_vpc.id

  tags = {
    Name = "cache-igw"
  }
}

#Route Table publique
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.cache_vpc.id

  route{
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.cache_igw.id
  }

  tags = {
    Name = "public-route-table"
  }
}

#Association des sous-réseaux publics
resource "aws_route_table_association" "web_a" {
  subnet_id = aws_subnet.web_a.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "web_b" {
  subnet_id = aws_subnet.web_b.id
  route_table_id = aws_route_table.public.id
}

#Security group pour les instances Web
resource "aws_security_group" "web" {
  name = "web-sg"
  description = "Security group for web instances"
  vpc_id = aws_vpc.cache_vpc.id

  ingress{
    from_port = 80
    to_port = 80
    protocol = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "HTTP access"
  }

  ingress{
    from_port = 443
    to_port = 443
    protocol = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "HTTPS access"
  }

  ingress{
    from_port = 22
    to_port = 22
    protocol = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "SSH access"
  }

  egress{
    from_port = 0
    to_port = 0
    protocol = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound traffic"
  }

  tags = {
    Name = "web-security-group"
  }
}

#Elasticache subnet group
resource "aws_elasticache_subnet_group" "redis" {
  name = "redis-cache-subnet"
  subnet_ids = [aws_subnet.cache_a.id, aws_subnet.cache_b.id]

  tags = {
    Name = "redis-subnet-group"
  }
}

#Security Group Redis
resource "aws_security_group" "redis" {
  name = "redis-sg"
  description = "Redis Security group"
  vpc_id = aws_vpc.cache_vpc.id
  
  ingress{
    from_port = 6379
    to_port = 6379
    protocol = "tcp"
    security_groups = [aws_security_group.web.id]
    description = "Redis access from web instances"
  }

  egress{
    from_port = 0
    to_port = 0
    protocol = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound traffic"
  }

  tags = {
    Name = "redis-security-group"
  }
}

#Elasticache Redis cluster
resource "aws_elasticache_cluster" "redis"{
    cluster_id = "web-cache"
    engine = "redis"
    node_type = "cache.t3.micro"
    num_cache_nodes = 1
    parameter_group_name = "default.redis6.x"
    engine_version = "6.2"
    port = 6379
    security_group_ids = [aws_security_group.redis.id]
    subnet_group_name = aws_elasticache_subnet_group.redis.name
    apply_immediately = true

    tags = {
      Name = "web-cache-redis"
      Tier = "Cache"
    }
}

#Security Group pour la base de données
resource "aws_security_group" "database" {
  name = "database-sg"
  description = "Database security group"
  vpc_id = aws_vpc.cache_vpc.id

  ingress{
    from_port = 3306
    to_port = 3306
    protocol = "tcp"
    security_groups = [aws_security_group.web.id]
    description = "MySQL access from web instances"
  }

  egress{
    from_port = 0
    to_port = 0
    protocol = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "database-security-group"
  }
}

#DB Subnet Group
resource "aws_db_subnet_group" "main" {
  name = "main-db-subnet-group"
  subnet_ids = [aws_subnet.db_a.id, aws_subnet.db_b.id]

  tags = {
    Name = "main-db-subnet-group"
  }
}

#RDS MySQL iInstance
resource "aws_db_instance" "mysql" {
  allocated_storage = 20
  storage_type = "gp2"
  engine = "mysql"
  engine_version = "8.0.42"  # Version stable de MySQL
  instance_class = "db.t3.micro"
  db_name = "webappdb"
  username = "admin"
  password = "pasword123"
  #parameter_group_name = "default.mysql8.0"
  skip_final_snapshot = true
  db_subnet_group_name = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.database.id]
  multi_az = false
  publicly_accessible = false

  tags = {
    Name = "webapp-database"
    Tier = "Database"
  }
}

#Instance EC2 web
resource "aws_instance" "web_app_a" {
  ami = "ami-0c02fb55956c7d316"
  instance_type = "t3.micro"
  subnet_id = aws_subnet.web_a.id
  vpc_security_group_ids = [aws_security_group.web.id]
  key_name = aws_key_pair.generated_key.key_name

  user_data = <<-EOF
    #!/bin/bash
    apt-get update -y
    apt-get install -y apache2 mysql
    systemctl start apache2
    systemctl enable apache2

    #Configuration de l'application
    car > /var/www/html/config.php << 'EOL'
        <?php
            define('REDIS_HOST', '${aws_elasticache_cluster.redis.cache_nodes.0.address}');
            define('REDIS_PORT', '${aws_elasticache_cluster.redis.port}');
            define('DB_HOST', '${aws_db_instance.mysql.address}');
            define('DB_PASS', 'password');
            define('DB_NAME', '${aws_db_instance.mysql.db_name}');
        ?>
    EOL

    echo "<h1>Web Application A - Redis Cache Enabled</h1>" > /var/www/html/index.html
    echo "<p>RedisEndpoint : ${aws_elasticache_cluster.redis.cache_nodes.0.address}</p>" >> /var/www/html/index.html
  EOF

  tags = {
    Name = "web-app-a"
    Tier = "Web"
  }
}

resource "aws_instance" "web_app_b" {
  ami = "ami-0c02fb55956c7d316"
  instance_type = "t3.micro"
  subnet_id = aws_subnet.web_b.id
  vpc_security_group_ids = [aws_security_group.web.id]
  key_name = aws_key_pair.generated_key.key_name

  user_data = <<-EOF
    #!/bin/bash
    apt-get update -y
    apt-get install -y apache2 mysql
    systemctl start apache2
    systemctl enable apache2

    cat > /var/www/html/config.php <<'EOL'
        <?php
            define('REDIS_HOST', '${aws_elasticache_cluster.redis.cache_nodes.0.address}');
            define('REDIS_PORT', '${aws_elasticache_cluster.redis.port}');
            define('DB_HOST', '${aws_db_instance.mysql.address}');
            define('DB_PASS', 'password');
            define('DB_NAME', '${aws_db_instance.mysql.db_name}');
        ?>
    EOL

    echo "<h1>Web Application B - Redis Cache Enabled</h1>" > /var/www/html/index.html
    echo "<p>RedisEndpoint : ${aws_elasticache_cluster.redis.cache_nodes.0.address}</p>" >> /var/www/html/index.html
  EOF

  tags = {
    Name = "web-app-b"
    Tier = "Web"
  }
}

#Génération de la clé SSH
resource "tls_private_key" "wp_key" {
  algorithm = "RSA"
  rsa_bits = 4096
}

#Sauvegarde de la clé privée
resource "local_file" "private_key" {
  content = tls_private_key.wp_key.private_key_pem
  filename = "./wp-key.pem"
  file_permission = "0400"
}

#upload de la clé public vers AWS
resource "aws_key_pair" "generated_key" {
  key_name = "wp-key-app-cache"
  public_key = tls_private_key.wp_key.public_key_openssh
}

#Outputs
output "redis_endpoint" {
  description = "Redis connection endpoint"
  value = aws_elasticache_cluster.redis.cache_nodes.0.address
}

output "redis_port" {
  description = "Redis port"
  value = aws_elasticache_cluster.redis.port
}

output "database_endpoint" {
  description = "MySQL database endpoint"
  value = aws_db_instance.mysql.address
}

output "web_instance_ips" {
  description = "Public IPs of web instances"
  value = {
    web_app_a = aws_instance.web_app_a.public_ip
    web_app_b = aws_instance.web_app_b.public_ip
  }
}
