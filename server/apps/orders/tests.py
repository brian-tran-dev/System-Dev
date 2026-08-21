# RMIT University Vietnam
# Course: COSC2767|COSC2805 Systems Deployment and Operations
# Semester: 2026B
# Assessment: Assignment 2
# Author: YOUR TEAM
# ID: YOUR STUDENT IDS
# Created date: 21/08/2026
# Last modified: 21/08/2026
# Acknowledgement: RMIT Store repository documentation, Django and Prometheus documentation; AI-assisted drafting with OpenAI Codex.

from datetime import date
from decimal import Decimal

from django.urls import reverse
from django.test import SimpleTestCase, TestCase
from rest_framework import status
from rest_framework.test import APIClient

from apps.accounts.models import Role, User
from apps.catalog.models import Product
from apps.orders import payments
from apps.orders.models import Order, PaymentStatus


class PaymentLogicTests(SimpleTestCase):
    def test_luhn_validation_accepts_formatting_and_rejects_bad_numbers(self):
        self.assertTrue(payments.luhn_valid("4242 4242-4242 4242"))
        self.assertFalse(payments.luhn_valid("4242 4242 4242 4241"))
        self.assertFalse(payments.luhn_valid("123"))

    def test_card_brands_and_cvc_lengths(self):
        cases = {
            "4242424242424242": ("visa", 3),
            "5555555555554444": ("mastercard", 3),
            "378282246310005": ("amex", 4),
            "3530111333300000": ("jcb", 3),
            "6011111111111117": ("discover", 3),
        }
        for number, expected in cases.items():
            with self.subTest(number=number):
                self.assertEqual(
                    (payments.card_brand(number), payments.cvc_length_for(number)),
                    expected,
                )

    def test_expiry_month_is_valid_through_its_last_day(self):
        today = date(2026, 8, 21)
        self.assertFalse(payments.has_expired(8, 2026, today=today))
        self.assertTrue(payments.has_expired(7, 2026, today=today))

    def test_every_documented_approved_card_returns_only_safe_charge_data(self):
        for number, brand in payments.APPROVE_CARDS.items():
            with self.subTest(number=number):
                cvc = "1234" if brand == "amex" else "123"
                with self.assertLogs("apps.orders.payments", level="INFO") as logs:
                    charge = payments.authorise(number, 12, 2099, cvc, Decimal("12.34"))

                self.assertEqual(charge.brand, brand)
                self.assertEqual(charge.last4, number[-4:])
                self.assertEqual(charge.amount, "12.34")
                self.assertRegex(charge.reference, r"^ch_[0-9a-f]{24}$")
                self.assertNotIn(number, " ".join(logs.output))

    def test_documented_declines_preserve_machine_readable_reason(self):
        for number, (code, message) in payments.DECLINE_CARDS.items():
            with self.subTest(number=number):
                with self.assertRaises(payments.PaymentDeclined) as raised:
                    payments.authorise(number, 12, 2099, "123", Decimal("12.34"))

                self.assertEqual(raised.exception.status_code, status.HTTP_402_PAYMENT_REQUIRED)
                self.assertEqual(raised.exception.decline_code, code)
                self.assertEqual(str(raised.exception.detail), message)


class OrderAPITests(TestCase):
    def setUp(self):
        self.customer = User.objects.create_user("buyer@example.com", "password")
        self.other_customer = User.objects.create_user("other@example.com", "password")
        self.admin = User.objects.create_user(
            "admin@example.com", "password", role=Role.ADMIN
        )
        self.product = Product.objects.create(
            sku="OBS-001",
            name="Observable Widget",
            quantity=5,
            price=Decimal("10.00"),
            taxable=True,
        )
        self.client = APIClient()

    def checkout_payload(self, number):
        return {
            "items": [{"product": self.product.pk, "quantity": 2}],
            "payment": {
                "number": number,
                "exp_month": 12,
                "exp_year": 2099,
                "cvc": "123",
                "name_on_card": "RMIT Tester",
            },
        }

    def test_successful_checkout_creates_paid_order_and_decrements_stock(self):
        self.client.force_authenticate(self.customer)

        response = self.client.post(
            reverse("order-list"), self.checkout_payload("4242424242424242")
        )

        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        self.product.refresh_from_db()
        order = Order.objects.get()
        self.assertEqual(self.product.quantity, 3)
        self.assertEqual(order.user, self.customer)
        self.assertEqual(order.payment_status, PaymentStatus.PAID)
        self.assertEqual(order.subtotal, Decimal("20.00"))
        self.assertEqual(order.total_tax, Decimal("1.00"))
        self.assertEqual(order.total, Decimal("21.00"))
        self.assertEqual(order.card_last4, "4242")
        self.assertEqual(order.items.get().quantity, 2)
        self.assertNotIn("4242424242424242", str(response.data))

    def test_declined_checkout_creates_no_order_and_does_not_change_stock(self):
        self.client.force_authenticate(self.customer)

        response = self.client.post(
            reverse("order-list"), self.checkout_payload("4000000000009995")
        )

        self.assertEqual(response.status_code, status.HTTP_402_PAYMENT_REQUIRED)
        self.assertEqual(response.data["decline_code"], "insufficient_funds")
        self.assertEqual(Order.objects.count(), 0)
        self.product.refresh_from_db()
        self.assertEqual(self.product.quantity, 5)

    def test_checkout_requires_authentication(self):
        response = self.client.post(
            reverse("order-list"), self.checkout_payload("4242424242424242")
        )

        self.assertEqual(response.status_code, status.HTTP_401_UNAUTHORIZED)
        self.assertEqual(Order.objects.count(), 0)
        self.product.refresh_from_db()
        self.assertEqual(self.product.quantity, 5)

    def test_customer_cannot_read_another_customers_order_but_admin_can(self):
        order = Order.objects.create(user=self.customer)
        detail_url = reverse("order-detail", args=[order.pk])

        self.client.force_authenticate(self.other_customer)
        self.assertEqual(
            self.client.get(detail_url).status_code, status.HTTP_404_NOT_FOUND
        )

        self.client.force_authenticate(self.admin)
        self.assertEqual(self.client.get(detail_url).status_code, status.HTTP_200_OK)
