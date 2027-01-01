# Email alerts and CloudWatch alarms

variable "alert_email" {
  type = string
}

resource "aws_sns_topic" "alerts" {
  name = "rp-cloudship-dev-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

data "aws_lb" "this" {
  name       = "rp-cloudship-dev-alb"
  depends_on = [module.alb]
}

locals {
  alarms = {
    alb-5xx = {
      namespace  = "AWS/ApplicationELB"
      metric     = "HTTPCode_Target_5XX_Count"
      statistic  = "Sum"
      comparison = "GreaterThanThreshold"
      threshold  = 5
      dimensions = { LoadBalancer = data.aws_lb.this.arn_suffix }
    }
    ecs-cpu-high = {
      namespace  = "AWS/ECS"
      metric     = "CPUUtilization"
      statistic  = "Average"
      comparison = "GreaterThanThreshold"
      threshold  = 80
      dimensions = {
        ClusterName = "rp-cloudship-dev-cluster"
        ServiceName = "rp-cloudship-dev-svc"
      }
    }
    rds-cpu-high = {
      namespace  = "AWS/RDS"
      metric     = "CPUUtilization"
      statistic  = "Average"
      comparison = "GreaterThanThreshold"
      threshold  = 80
      dimensions = { DBInstanceIdentifier = "rp-cloudship-dev-db" }
    }
    rds-storage-low = {
      namespace  = "AWS/RDS"
      metric     = "FreeStorageSpace"
      statistic  = "Average"
      comparison = "LessThanThreshold"
      threshold  = 2000000000
      dimensions = { DBInstanceIdentifier = "rp-cloudship-dev-db" }
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "this" {
  for_each = local.alarms

  alarm_name          = "rp-cloudship-dev-${each.key}"
  namespace           = each.value.namespace
  metric_name         = each.value.metric
  statistic           = each.value.statistic
  comparison_operator = each.value.comparison
  threshold           = each.value.threshold
  dimensions          = each.value.dimensions
  period              = 300
  evaluation_periods  = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
}
