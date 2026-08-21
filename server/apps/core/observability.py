# RMIT University Vietnam
# Course: COSC2767|COSC2805 Systems Deployment and Operations
# Semester: 2026B
# Assessment: Assignment 2
# Author: YOUR TEAM
# ID: YOUR STUDENT IDS
# Created date: 21/08/2026
# Last modified: 21/08/2026
# Acknowledgement: RMIT Store repository documentation, Django and Prometheus documentation; AI-assisted drafting with OpenAI Codex.

"""Readiness checks and dependency-light Prometheus metrics."""

import logging
import platform
import time

import django
from django.conf import settings
from django.core.files.storage import default_storage
from django.db import DatabaseError, connections
from django.db.models import Count, Q
from django.http import HttpResponse

from apps.catalog.models import Product
from apps.orders.models import Order, PaymentStatus

logger = logging.getLogger("apps.core.health")
PROCESS_STARTED_AT = time.time()


def readiness_checks():
    """Return the availability of dependencies required to serve traffic."""
    checks = {"database": False, "storage": False}

    try:
        with connections["default"].cursor() as cursor:
            cursor.execute("SELECT 1")
            cursor.fetchone()
        checks["database"] = True
    except DatabaseError as exc:
        logger.error("Readiness check failed: database unreachable: %s", exc)

    try:
        default_storage.exists("__readyz_probe__")
        checks["storage"] = True
    except Exception as exc:  # noqa: BLE001 - any storage error means not ready
        logger.error("Readiness check failed: storage unreachable: %s", exc)

    return checks


def _label(value):
    return str(value).replace("\\", "\\\\").replace("\n", "\\n").replace('"', '\\"')


def metrics_view(request):
    """Expose build, runtime, readiness, catalogue, and order gauges."""
    checks = readiness_checks()
    products = None
    order_counts = None
    if checks["database"]:
        try:
            products = Product.objects.aggregate(
                active=Count("pk", filter=Q(is_active=True)),
                inactive=Count("pk", filter=Q(is_active=False)),
            )
            order_counts = dict(
                Order.objects.values_list("payment_status")
                .annotate(count=Count("pk"))
                .values_list("payment_status", "count")
            )
        except DatabaseError as exc:
            logger.error("Metrics collection failed: database query error: %s", exc)
            checks["database"] = False

    lines = [
        "# HELP rmit_store_build_info Build identity for the running application.",
        "# TYPE rmit_store_build_info gauge",
        (
            'rmit_store_build_info{version="%s",commit="%s"} 1'
            % (_label(settings.APP_VERSION), _label(settings.GIT_COMMIT))
        ),
        "# HELP rmit_store_runtime_info Runtime versions for the application process.",
        "# TYPE rmit_store_runtime_info gauge",
        (
            'rmit_store_runtime_info{django="%s",python="%s"} 1'
            % (_label(django.get_version()), _label(platform.python_version()))
        ),
        "# HELP rmit_store_process_start_time_seconds Unix time when this process started.",
        "# TYPE rmit_store_process_start_time_seconds gauge",
        f"rmit_store_process_start_time_seconds {PROCESS_STARTED_AT:.3f}",
        "# HELP rmit_store_process_uptime_seconds Application process uptime.",
        "# TYPE rmit_store_process_uptime_seconds gauge",
        f"rmit_store_process_uptime_seconds {time.time() - PROCESS_STARTED_AT:.3f}",
        "# HELP rmit_store_ready Whether all required dependencies are available.",
        "# TYPE rmit_store_ready gauge",
        f"rmit_store_ready {int(all(checks.values()))}",
        "# HELP rmit_store_dependency_ready Availability of each required dependency.",
        "# TYPE rmit_store_dependency_ready gauge",
    ]
    lines.extend(
        f'rmit_store_dependency_ready{{dependency="{name}"}} {int(ready)}'
        for name, ready in checks.items()
    )

    if products is not None and order_counts is not None:
        lines.extend(
            [
                "# HELP rmit_store_catalogue_products Products by storefront state.",
                "# TYPE rmit_store_catalogue_products gauge",
                f'rmit_store_catalogue_products{{state="active"}} {products["active"]}',
                f'rmit_store_catalogue_products{{state="inactive"}} {products["inactive"]}',
                "# HELP rmit_store_orders Orders by payment state.",
                "# TYPE rmit_store_orders gauge",
            ]
        )
        lines.extend(
            f'rmit_store_orders{{payment_status="{state}"}} {order_counts.get(state, 0)}'
            for state in PaymentStatus.values
        )

    response = HttpResponse(
        "\n".join(lines) + "\n",
        content_type="text/plain; version=0.0.4; charset=utf-8",
    )
    response["Cache-Control"] = "no-store"
    return response
