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

from django.db import connection
from django.test import TestCase
from django.urls import reverse
from rest_framework import status
from rest_framework.test import APIClient

from apps.catalog.models import Product


class CataloguePostgresIntegrationTests(TestCase):
    def test_catalogue_api_reads_a_product_from_postgresql(self):
        product = Product.objects.create(
            sku="PG-001",
            name="Postgres-backed Product",
            quantity=4,
            price=Decimal("19.95"),
        )

        response = APIClient().get(reverse("product-list"))

        self.assertEqual(connection.vendor, "postgresql")
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["count"], 1)
        self.assertEqual(response.data["results"][0]["id"], product.pk)
        self.assertEqual(response.data["results"][0]["sku"], "PG-001")
