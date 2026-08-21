# RMIT University Vietnam
# Course: COSC2767|COSC2805 Systems Deployment and Operations
# Semester: 2026B
# Assessment: Assignment 2
# Author: YOUR TEAM
# ID: YOUR STUDENT IDS
# Created date: 21/08/2026
# Last modified: 21/08/2026
# Acknowledgement: RMIT Store repository documentation, Django and Prometheus documentation; AI-assisted drafting with OpenAI Codex.

from decimal import Decimal

from django.test import TestCase, override_settings

from apps.catalog.models import Product


class MetricsEndpointTests(TestCase):
    @override_settings(APP_VERSION='2.4.1"rc', GIT_COMMIT="abc123")
    def test_metrics_are_public_prometheus_text_with_build_and_readiness_data(self):
        Product.objects.create(
            sku="METRIC-001",
            name="Metric Product",
            quantity=1,
            price=Decimal("5.00"),
        )

        response = self.client.get("/metrics")
        body = response.content.decode()

        self.assertEqual(response.status_code, 200)
        self.assertTrue(response["Content-Type"].startswith("text/plain"))
        self.assertEqual(response["Cache-Control"], "no-store")
        self.assertIn(
            'rmit_store_build_info{version="2.4.1\\"rc",commit="abc123"} 1',
            body,
        )
        self.assertIn("rmit_store_ready 1", body)
        self.assertIn(
            'rmit_store_dependency_ready{dependency="database"} 1', body
        )
        self.assertIn('rmit_store_catalogue_products{state="active"} 1', body)
