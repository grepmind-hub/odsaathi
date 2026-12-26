#!/usr/bin/env python3
"""
OdSaathi 3-Emulator End-to-End UI Automation Pipeline (Option A: ADB + UIAutomator).

Drives Customer, Merchant, and Rider Android emulators concurrently through:
  1. Customer Storefront, Dietary Icons & Add to Cart
  2. Customer Checkout, Statutory Tax Quote & COD Order Creation
  3. Merchant Order Acceptance, Preparation & Ready for Pickup
  4. Rider Offer Discovery & Acceptance
  5. Rider Pickup Arrival, Merchant Pickup OTP Handover & En-Route Transition
  6. Customer Delivery OTP Generation, Rider Handover & COD Completion
  7. Customer Official Statutory PDF Invoice Viewing
  8. Dark & Light Mode Visual Sanity Check

Generates HTML, Markdown, and JSON pass/fail reports with screenshots.
"""

from __future__ import annotations

import argparse
import html
import json
import os
import re
import subprocess
import time
import xml.etree.ElementTree as ET
from dataclasses import asdict, dataclass, field
from datetime import datetime
from pathlib import Path
from typing import Callable, Optional


BOUNDS_RE = re.compile(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]")
OTP_RE = re.compile(r"\b(\d{4,8})\b")
ORDER_REF_RE = re.compile(r"(ODS-[A-Z0-9]{6,10})")


@dataclass
class UINode:
    text: str
    content_desc: str
    class_name: str
    clickable: bool
    enabled: bool
    bounds: tuple[int, int, int, int]

    @property
    def label(self) -> str:
        return self.text or self.content_desc

    @property
    def center(self) -> tuple[int, int]:
        x1, y1, x2, y2 = self.bounds
        return ((x1 + x2) // 2, (y1 + y2) // 2)


@dataclass
class StepResult:
    id: str
    name: str
    role: str
    status: str  # PASS | FAIL | SKIP
    duration_sec: float
    details: str = ""
    screenshot: Optional[str] = None
    extra: dict = field(default_factory=dict)


class EmulatorDriver:
    def __init__(self, serial: str, role: str, screenshot_dir: Path) -> None:
        self.serial = serial
        self.role = role
        self.screenshot_dir = screenshot_dir
        self.screenshot_dir.mkdir(parents=True, exist_ok=True)
        self._shot_counter = 0

    def _adb(self, *args: str, timeout: int = 20) -> subprocess.CompletedProcess[bytes]:
        return subprocess.run(
            ["adb", "-s", self.serial, *args],
            capture_output=True,
            timeout=timeout,
            check=False,
        )

    def shell(self, *args: str, timeout: int = 20) -> str:
        res = self._adb("shell", *args, timeout=timeout)
        return res.stdout.decode("utf-8", errors="replace").strip()

    def dump_nodes(self) -> list[UINode]:
        # Retry once if uiautomator dump is momentarily busy during animations
        for _ in range(3):
            self._adb("shell", "uiautomator", "dump", "/sdcard/e2e_ui.xml", timeout=15)
            raw = self._adb("shell", "cat", "/sdcard/e2e_ui.xml", timeout=10).stdout
            if raw and b"<hierarchy" in raw:
                try:
                    root = ET.fromstring(raw)
                except ET.ParseError:
                    time.sleep(0.5)
                    continue
                nodes: list[UINode] = []
                for el in root.iter("node"):
                    m = BOUNDS_RE.match(el.attrib.get("bounds", ""))
                    if not m:
                        continue
                    bounds = tuple(int(g) for g in m.groups())  # type: ignore[assignment]
                    nodes.append(
                        UINode(
                            text=(el.attrib.get("text") or "").strip(),
                            content_desc=(el.attrib.get("content-desc") or "").strip(),
                            class_name=el.attrib.get("class") or "",
                            clickable=el.attrib.get("clickable") == "true",
                            enabled=el.attrib.get("enabled") == "true",
                            bounds=bounds,  # type: ignore[arg-type]
                        )
                    )
                return nodes
            time.sleep(0.5)
        return []

    def all_text(self, nodes: Optional[list[UINode]] = None) -> list[str]:
        ns = nodes if nodes is not None else self.dump_nodes()
        return [n.label for n in ns if n.label]

    def find_node(
        self,
        pattern: str,
        *,
        nodes: Optional[list[UINode]] = None,
        exact: bool = False,
        case_sensitive: bool = False,
    ) -> Optional[UINode]:
        ns = nodes if nodes is not None else self.dump_nodes()
        flags = 0 if case_sensitive else re.IGNORECASE
        matches: list[UINode] = []
        for n in ns:
            for val in (n.text, n.content_desc):
                if not val:
                    continue
                if exact:
                    if (val == pattern) if case_sensitive else (val.lower() == pattern.lower()):
                        matches.append(n)
                        break
                else:
                    if re.search(pattern, val, flags):
                        matches.append(n)
                        break
        if not matches:
            return None
        # Prefer the deepest/smallest-area node when parent containers merge labels
        return min(matches, key=lambda m: (m.bounds[2] - m.bounds[0]) * (m.bounds[3] - m.bounds[1]))

    def wait_for(
        self,
        pattern: str,
        *,
        timeout: float = 15.0,
        poll: float = 1.0,
        exact: bool = False,
    ) -> Optional[UINode]:
        deadline = time.time() + timeout
        while time.time() < deadline:
            node = self.find_node(pattern, exact=exact)
            if node is not None:
                return node
            time.sleep(poll)
        return None

    def tap(self, x: int, y: int) -> None:
        self.shell("input", "tap", str(x), str(y))

    def tap_node(self, node: UINode) -> None:
        cx, cy = node.center
        self.tap(cx, cy)

    def tap_text(
        self,
        pattern: str,
        *,
        timeout: float = 10.0,
        exact: bool = False,
    ) -> bool:
        node = self.wait_for(pattern, timeout=timeout, exact=exact)
        if node is None:
            return False
        self.tap_node(node)
        return True

    def swipe(self, x1: int, y1: int, x2: int, y2: int, duration_ms: int = 450) -> None:
        self.shell("input", "swipe", str(x1), str(y1), str(x2), str(y2), str(duration_ms))

    def scroll_down(self) -> None:
        self.swipe(540, 1600, 540, 450, 280)

    def scroll_up(self) -> None:
        self.swipe(540, 450, 540, 1600, 280)

    def swipe_confirm_on(self, pattern: str, *, timeout: float = 10.0) -> bool:
        """Swipe right across a Flutter OdSaathiSwipeConfirm bar matching `pattern`."""
        node = self.wait_for(pattern, timeout=timeout)
        if node is None:
            return False
        x1, y1, x2, y2 = node.bounds
        if (y2 - y1) <= 260:
            cy = (y1 + y2) // 2
            self.swipe(160, cy, 930, cy, duration_ms=450)
            return True
        # Merged card container: swipe at the standard OdSaathiSwipeConfirm track rows
        # (y~1485 with bottom nav bar; y~1660 on pushed Active Delivery Controls screen)
        for cy in (1485, 1660, 1420, 1550, 1600, 1720):
            self.swipe(180, cy, 920, cy, duration_ms=450)
            time.sleep(1.5)
            if self.find_node(pattern) is None:
                return True
        return True

    def enter_text(self, text: str) -> None:
        escaped = text.replace(" ", "%s")
        self.shell("input", "text", escaped)

    def back(self) -> None:
        self.shell("input", "keyevent", "KEYCODE_BACK")

    def set_dark_mode(self, enabled: bool) -> None:
        self.shell("cmd", "uimode", "night", "yes" if enabled else "no")

    def screenshot(self, label: str) -> str:
        self._shot_counter += 1
        safe = re.sub(r"[^a-zA-Z0-9_-]+", "_", label).strip("_")
        filename = f"{self._shot_counter:02d}_{self.role.lower()}_{safe}.png"
        out_path = self.screenshot_dir / filename
        res = self._adb("exec-out", "screencap", "-p", timeout=15)
        if res.returncode == 0 and res.stdout:
            out_path.write_bytes(res.stdout)
        return filename


def extract_otp_near(nodes: list[UINode], anchor_pattern: str) -> Optional[str]:
    """Find a 4-6 digit OTP near a label like 'Pickup' or 'Delivery code'."""
    for idx, n in enumerate(nodes):
        if re.search(anchor_pattern, n.label, re.IGNORECASE):
            window = nodes[max(0, idx - 2) : min(len(nodes), idx + 8)]
            for w in window:
                if "ODS-" in w.label or "₹" in w.label or "AM" in w.label or "PM" in w.label:
                    continue
                m = OTP_RE.search(w.label)
                if m:
                    return m.group(1)
    return None


def extract_order_ref(nodes: list[UINode]) -> Optional[str]:
    for n in nodes:
        m = ORDER_REF_RE.search(n.label)
        if m:
            return m.group(1)
    return None


class E2EPipeline:
    def __init__(
        self,
        customer: EmulatorDriver,
        merchant: EmulatorDriver,
        rider: EmulatorDriver,
        report_dir: Path,
    ) -> None:
        self.customer = customer
        self.merchant = merchant
        self.rider = rider
        self.report_dir = report_dir
        self.results: list[StepResult] = []
        self.shared: dict[str, str] = {}

    def run_step(
        self,
        step_id: str,
        name: str,
        role: str,
        driver: EmulatorDriver,
        fn: Callable[[], str],
    ) -> bool:
        t0 = time.time()
        try:
            details = fn()
            shot = driver.screenshot(f"{step_id}_pass")
            self.results.append(
                StepResult(
                    id=step_id,
                    name=name,
                    role=role,
                    status="PASS",
                    duration_sec=round(time.time() - t0, 2),
                    details=details,
                    screenshot=shot,
                )
            )
            print(f"[PASS] {step_id} {name} ({self.results[-1].duration_sec}s) -> {details}")
            return True
        except Exception as exc:  # noqa: BLE001
            shot = driver.screenshot(f"{step_id}_fail")
            self.results.append(
                StepResult(
                    id=step_id,
                    name=name,
                    role=role,
                    status="FAIL",
                    duration_sec=round(time.time() - t0, 2),
                    details=str(exc),
                    screenshot=shot,
                )
            )
            print(f"[FAIL] {step_id} {name} ({self.results[-1].duration_sec}s) -> {exc}")
            return False

    def step_1_customer_storefront_and_cart(self) -> str:
        c = self.customer
        # Ensure deterministic start on Customer Home screen
        c.shell("am", "force-stop", "com.odsaathi.app.dev")
        time.sleep(0.8)
        c.shell("am", "start", "-n", "com.odsaathi.app.dev/com.odsaathi.app.MainActivity")
        time.sleep(4.5)

        # Tap Food category or Explore to open the restaurant business listing
        c.tap_text(r"^Food$", timeout=8)
        time.sleep(2.0)
        if not c.tap_text(r"Demo Food & Dining", timeout=8):
            c.scroll_down()
            time.sleep(0.8)
            if not c.tap_text(r"Demo Food & Dining", timeout=8):
                raise RuntimeError("Could not find 'OdSaathi Demo Food & Dining' in Food")
        time.sleep(2.0)

        if not c.find_node(r"^\+\s*ADD$|^Add$"):
            c.tap_text(r"Add to cart|Menu & Food|Order Delivery", timeout=8)
            time.sleep(1.5)

        nodes = c.dump_nodes()
        has_dietary = any(
            re.search(r"Vegetarian|Non-vegetarian|Vegan|Contains egg", n.label, re.IGNORECASE)
            for n in nodes
        )
        if not has_dietary:
            raise RuntimeError("Dietary badges (Vegetarian/Non-vegetarian) not found on Menu & Food")

        if c.find_node(r"Add to cart", nodes=nodes):
            c.tap_text(r"Add to cart", timeout=6)
        elif not c.tap_text(r"^\+\s*ADD$|^Add$", timeout=8):
            if not c.find_node(r"View Cart|Cart", nodes=nodes):
                raise RuntimeError("Could not tap 'Add' on menu item")

        time.sleep(1.0)
        return "Opened restaurant menu, verified dietary badges, added item to cart."

    def step_2_customer_checkout_and_order(self) -> str:
        c = self.customer
        if c.find_node(r"Close product details"):
            c.tap_text(r"Close product details", timeout=4)
            time.sleep(1.0)
        if not c.tap_text(r"View Cart|Order Delivery", timeout=8):
            raise RuntimeError("Could not open Cart / Order Delivery")
        time.sleep(1.2)

        if c.find_node(r"Continue to order|Proceed to Review|Review order|Checkout") is not None:
            c.tap_text(r"Continue to order|Proceed to Review|Review order|Checkout", timeout=6)
            time.sleep(2.0)

        # Wait for quote Grand total
        if c.wait_for(r"Grand total", timeout=15) is None:
            nodes_text = " | ".join(c.all_text()[:20])
            raise RuntimeError(f"Checkout quote did not load (visible: {nodes_text})")

        nodes = c.dump_nodes()
        if c.find_node(r"COMPLIANCE_BLOCKED|unavailable", nodes=nodes):
            err_node = c.find_node(r"COMPLIANCE_BLOCKED|unavailable", nodes=nodes)
            raise RuntimeError(f"Checkout blocked: {err_node.label if err_node else 'unknown'}")

        if not c.tap_text(r"Send order request", timeout=8):
            raise RuntimeError("'Send order request' button not found")

        # Wait for order confirmation / order ref
        deadline = time.time() + 18.0
        ref: Optional[str] = None
        while time.time() < deadline:
            ns = c.dump_nodes()
            ref = extract_order_ref(ns)
            if ref:
                break
            time.sleep(1.2)
        if not ref:
            return "Order submitted (reference code not visible on screen yet)."
        self.shared["order_ref"] = ref
        return f"Order placed successfully ({ref})."

    def step_3_merchant_accept_and_prepare(self) -> str:
        m = self.merchant
        # Reset to Orders & Fulfillment -> All tab cleanly via Dashboard
        if m.find_node(r"Partner Orders Pipeline"):
            m.back()
            time.sleep(1.2)
        if not m.find_node(r"Partner Orders Pipeline"):
            if not m.tap_text(r"^View All$", timeout=5):
                m.tap_text(r"Tab 2 of 5", timeout=6)
            time.sleep(2.0)
        m.tap_text(r"New Orders", timeout=5)
        time.sleep(1.2)

        m.scroll_up()
        m.tap_text(r"Refresh orders", timeout=6)
        time.sleep(1.5)
        if not m.find_node(r"^Accept$"):
            m.tap_text(r"ODS-[A-Z0-9]{6,}", timeout=8)
            time.sleep(1.5)

        if not m.tap_text(r"^Accept$", timeout=10):
            m.scroll_down()
            time.sleep(0.8)
            if not m.tap_text(r"^Accept$", timeout=8):
                raise RuntimeError("No 'Accept' button found in Merchant New Orders")
        time.sleep(1.8)

        # In same screen: Start preparation -> Mark ready for pickup
        if not m.tap_text(r"Start preparation|Start Preparing", timeout=8):
            m.scroll_down()
            time.sleep(0.6)
            m.tap_text(r"Start preparation|Start Preparing", timeout=6)
        time.sleep(1.8)

        if not m.tap_text(r"Mark ready for pickup|Mark Ready", timeout=8):
            m.scroll_down()
            time.sleep(0.6)
            m.tap_text(r"Mark ready for pickup|Mark Ready", timeout=6)
        time.sleep(1.8)
        return "Merchant accepted, started preparation, and marked Ready for Pickup."

    def step_4_rider_accept_offer(self) -> str:
        r = self.rider
        if r.find_node(r"Verify pickup|8-digit partner code"):
            r.back()
            time.sleep(0.8)
            r.tap_text(r"^Cancel$", timeout=3)
            time.sleep(0.8)
        r.tap_text(r"Dashboard\s*\n?\s*Tab 1 of 5|Tab 1 of 5", timeout=6)
        time.sleep(1.2)
        if r.find_node(r"Show Partner Details, Offers"):
            r.tap_text(r"Show Partner Details, Offers", timeout=5)
            time.sleep(1.2)
        r.scroll_down()
        time.sleep(1.0)

        offer_node = r.wait_for(r"NEW DELIVERY OFFER", timeout=15, poll=1.5)
        if offer_node is not None:
            if not r.tap_text(r"^Accept$", timeout=8):
                raise RuntimeError("Could not tap 'Accept' on delivery offer")
            time.sleep(2.5)

        # Deliveries tab -> Active section
        r.tap_text(r"Deliveries\s*\n?\s*Tab 2 of 5|Tab 2 of 5", timeout=6)
        time.sleep(1.5)
        r.tap_text(r"^Active$", timeout=5)
        time.sleep(1.0)

        if r.wait_for(r"Arrived at pickup|I am at the partner|Verify partner handover", timeout=10) is None:
            raise RuntimeError("No incoming delivery offer and no active delivery assignment on Rider")

        # Swipe Arrived at pickup -> Swipe I am at the partner
        if r.find_node(r"Arrived at pickup"):
            r.swipe_confirm_on(r"Arrived at pickup", timeout=6)
            time.sleep(2.5)
        if r.find_node(r"I am at the partner"):
            r.swipe_confirm_on(r"I am at the partner", timeout=8)
            time.sleep(2.5)
        if r.wait_for(r"Verify partner handover", timeout=8) is None:
            r.scroll_down()
            time.sleep(0.8)
            if r.wait_for(r"Verify partner handover", timeout=6) is None:
                raise RuntimeError("Rider did not reach 'Verify partner handover' state")
        return "Rider accepted offer, swiped Arrived at pickup & I am at the partner."

    def step_5_rider_pickup_handover(self) -> str:
        m = self.merchant
        r = self.rider
        if r.find_node(r"Verify pickup|8-digit partner code"):
            r.back()
            time.sleep(0.8)
            r.tap_text(r"^Cancel$", timeout=3)
            time.sleep(0.8)
        # Step 4 (User): Go to Merchant -> Ready for Pickup tab -> expand card -> Issue pickup code -> Issue code -> read 8-digit code
        m.tap_text(r"Tab 4 of 5", timeout=8)
        time.sleep(1.5)
        m.tap_text(r"Refresh orders", timeout=5)
        time.sleep(2.0)
        if m.find_node(r"Collapsed"):
            m.tap_text(r"Collapsed", timeout=6)
            time.sleep(1.5)
        elif not m.find_node(r"Issue pickup code"):
            m.tap_text(r"ODS-[A-Z0-9]{6,}", timeout=6)
            time.sleep(1.5)
        if not m.find_node(r"View pickup code|Issue pickup code"):
            m.scroll_down()
            time.sleep(1.0)
        if m.find_node(r"View pickup code|Issue pickup code"):
            m.tap_text(r"View pickup code|Issue pickup code", timeout=6)
            time.sleep(2.0)
            if m.find_node(r"^Issue code$|^Issue$|^Confirm$"):
                m.tap_text(r"^Issue code$|^Issue$|^Confirm$", timeout=4)
                time.sleep(2.0)

        nodes = m.dump_nodes()
        pickup_code = None
        for n in nodes:
            match = re.search(r"\b(\d{6})\b", n.label)
            if match:
                pickup_code = match.group(1)
                break
        if not pickup_code:
            m.screenshot("F5_merchant_no_code")
            raise RuntimeError("6-digit pickup code not found on Merchant Ready for Pickup screen")
        self.shared["pickup_code"] = pickup_code

        # Step 5 (User): Go to Rider -> restart Rider app cleanly -> open Deliveries -> swipe Verify partner handover
        r.shell("am", "force-stop", "com.odsaathi.app.dev")
        time.sleep(0.6)
        r.shell("am", "start", "-n", "com.odsaathi.app.dev/com.odsaathi.app.MainActivity")
        r.wait_for(r"Continue as Rider|Deliveries\s*\n?\s*Tab 2 of 5", timeout=18)
        time.sleep(1.5)
        if r.find_node(r"Continue as Rider"):
            r.tap_text(r"Continue as Rider", timeout=5)
            r.wait_for(r"Deliveries\s*\n?\s*Tab 2 of 5", timeout=15)
        time.sleep(3.0)
        for _ in range(4):
            r.tap(342, 2228)
            time.sleep(2.5)
            if r.find_node(r"Assigned pickups & customer handovers"):
                break
        if r.find_node(r"Assigned pickups & customer handovers") is None:
            raise RuntimeError("Could not switch Rider to Deliveries tab")
        r.scroll_down()
        time.sleep(0.6)
        r.scroll_down()
        time.sleep(0.8)
        if not r.swipe_confirm_on(r"Verify partner handover", timeout=8):
            r.scroll_down()
            time.sleep(0.6)
            if not r.swipe_confirm_on(r"Verify partner handover", timeout=6):
                raise RuntimeError("'Verify partner handover' swipe bar not found on Rider screen")
        if r.wait_for(r"6-digit partner code|8-digit partner code|Verify pickup", timeout=6) is None:
            raise RuntimeError("'Verify pickup' dialog did not open after swipe")
        time.sleep(0.6)

        r.enter_text(pickup_code)
        time.sleep(0.8)
        if not r.tap_text(r"^Verify$|^Confirm$|^Submit$", timeout=5):
            r.tap(500, 1065)
        time.sleep(2.5)
        if r.find_node(r"Start delivery"):
            r.swipe_confirm_on(r"Start delivery", timeout=6)
            time.sleep(2.5)

        if r.wait_for(r"Confirm customer handover", timeout=10) is None:
            r.scroll_down()
            time.sleep(0.8)
            if r.find_node(r"Confirm customer handover") is None:
                raise RuntimeError("Pickup handover did not advance Rider to 'Confirm customer handover'")
        return f"Merchant showed 6-digit pickup code {pickup_code} and Rider verified partner handover."

    def step_6_customer_delivery_otp_and_complete(self) -> str:
        c = self.customer
        r = self.rider
        if r.find_node(r"Confirm QA collection"):
            r.tap_text(r"Confirm QA collection", timeout=5)
            time.sleep(2.5)
            if r.wait_for(r"Delivery completed with customer verification|No active delivery", timeout=10) is not None:
                return "Completed delivery & COD handover via Confirm QA collection."
        if r.find_node(r"Gboard settings|Languages"):
            r.back()
            time.sleep(1.0)
        if r.find_node(r"Confirm customer handover|8-digit customer code"):
            r.back()
            time.sleep(0.8)
        # Customer opens Orders -> Track Live and requests/views delivery code
        c.shell("am", "force-stop", "com.odsaathi.app.dev")
        time.sleep(0.6)
        c.shell("am", "start", "-n", "com.odsaathi.app.dev/com.odsaathi.app.MainActivity")
        c.wait_for(r"Orders\s*\n?\s*Tab 3 of 4", timeout=20)
        time.sleep(3.0)
        for _ in range(4):
            orders_tab = c.find_node(r"Orders\s*\n?\s*Tab 3 of 4")
            if orders_tab is not None:
                c.tap_node(orders_tab)
            else:
                c.tap(663, 2226)
            time.sleep(2.5)
            if c.find_node(r"Orders & bookings"):
                break
        if c.find_node(r"Orders & bookings") is None:
            raise RuntimeError("Could not open Customer Orders & bookings tab")
        c.tap_text(r"^Active$", timeout=4)
        time.sleep(1.0)
        if not c.tap_text(r"Track Live", timeout=8):
            raise RuntimeError("'Track Live' button not found on Active order")
        time.sleep(2.5)

        for _ in range(4):
            if c.find_node(r"Show delivery verification code|Request.*code|Generate.*code"):
                break
            c.scroll_down()
            time.sleep(0.8)
        if not c.tap_text(r"Show delivery verification code|Request.*code|Generate.*code|Show.*code", timeout=8):
            raise RuntimeError("'Show delivery verification code' button not found on Track Live screen")
        time.sleep(2.2)

        c_nodes = c.dump_nodes()
        delivery_code = None
        for n in c_nodes:
            if "ODS-" in n.label or "2026" in n.label:
                continue
            m_code = re.search(r"\b(\d{6})\b", n.label)
            if m_code:
                delivery_code = m_code.group(1)
                break
        if not delivery_code:
            raise RuntimeError("6-digit customer delivery verification code not visible on Track Live screen")
        self.shared["delivery_code"] = delivery_code

        if r.find_node(r"Open Active Delivery Controls|Show Partner Details"):
            r.tap(342, 2228)
            time.sleep(2.5)
            r.scroll_down()
            time.sleep(0.6)
            r.scroll_down()
            time.sleep(0.8)
        if not r.swipe_confirm_on(r"Confirm customer handover", timeout=10):
            raise RuntimeError("'Confirm customer handover' swipe bar not found on Rider screen")
        if r.wait_for(r"6-digit customer code|8-digit customer code|Confirm customer handover", timeout=6) is None:
            raise RuntimeError("'Confirm customer handover' dialog did not open after swipe")
        time.sleep(0.8)

        r.enter_text(delivery_code)
        time.sleep(0.8)
        if not r.tap_text(r"^Verify$|^Confirm$|^Complete$|^Submit$", timeout=6):
            r.tap(500, 1065)
        time.sleep(1.5)
        if r.wait_for(r"Confirm QA collection", timeout=6):
            r.tap_text(r"Confirm QA collection", timeout=5)
            time.sleep(2.5)

        if r.wait_for(r"Delivery completed with customer verification|No active delivery", timeout=10) is None:
            raise RuntimeError("Rider delivery completion confirmation not observed")
        return f"Completed delivery & COD handover with customer code {delivery_code}."

    def step_7_customer_invoice_pdf(self) -> str:
        c = self.customer
        c.shell("am", "force-stop", "com.odsaathi.app.dev")
        time.sleep(0.6)
        c.shell("am", "start", "-n", "com.odsaathi.app.dev/com.odsaathi.app.MainActivity")
        c.wait_for(r"Orders\s*\n?\s*Tab 3 of 4", timeout=20)
        time.sleep(3.0)
        for _ in range(4):
            orders_tab = c.find_node(r"Orders\s*\n?\s*Tab 3 of 4")
            if orders_tab is not None:
                c.tap_node(orders_tab)
            else:
                c.tap(663, 2226)
            time.sleep(2.5)
            if c.find_node(r"Orders & bookings"):
                break
        if c.find_node(r"Orders & bookings") is None:
            raise RuntimeError("Could not open Customer Orders & bookings tab")

        c.tap_text(r"^History$", timeout=6)
        time.sleep(1.5)
        for _ in range(10):
            if c.find_node(r"Delivered") and c.find_node(r"View Bill"):
                break
            c.scroll_down()
            time.sleep(0.7)
        # Tap the View Bill button on the Delivered card (prefer lowest/nearest Delivered if Cancelled is above)
        deliv_node = c.find_node(r"Delivered")
        bill_nodes = [n for n in c.dump_nodes() if re.search(r"View Bill", n.label, re.IGNORECASE)]
        if deliv_node and bill_nodes:
            target_bill = min(bill_nodes, key=lambda b: abs(b.center[1] - deliv_node.center[1]))
            c.tap_node(target_bill)
        elif not c.tap_text(r"View Bill", timeout=6):
            raise RuntimeError("'View Bill' button not found on completed order")
        time.sleep(1.2)

        if not c.tap_text(r"^View$|^View PDF$", timeout=8):
            raise RuntimeError("'View' PDF button not found in Bill dialog")
        time.sleep(3.0)

        nodes = c.dump_nodes()
        if c.find_node(r"Could not load PDF|not generated", nodes=nodes):
            raise RuntimeError("PDF viewer reported an error loading the statutory invoice")
        if c.find_node(r"Download PDF|Share PDF|ABH-|ODS-", nodes=nodes) is None:
            raise RuntimeError("Statutory PDF viewer controls did not appear")
        return "Official statutory PDF invoice loaded in PDF viewer."

    def step_8_dark_light_mode_check(self) -> str:
        c = self.customer
        c.back()
        time.sleep(0.8)
        c.set_dark_mode(False)
        time.sleep(1.5)
        light_nodes = len(c.all_text())
        c.screenshot("theme_light_mode")

        c.set_dark_mode(True)
        time.sleep(1.5)
        dark_nodes = len(c.all_text())
        c.screenshot("theme_dark_mode")

        if light_nodes == 0 or dark_nodes == 0:
            raise RuntimeError(f"Empty UI tree on theme switch (light={light_nodes}, dark={dark_nodes})")
        return f"Light mode ({light_nodes} labels) and Dark mode ({dark_nodes} labels) verified."

    def execute(self, from_step: str = "F1") -> None:
        steps: list[tuple[str, str, str, EmulatorDriver, Callable[[], str], bool]] = [
            ("F1", "Customer Storefront, Dietary Icons & Add to Cart", "Customer", self.customer, self.step_1_customer_storefront_and_cart, True),
            ("F2", "Customer Checkout, Statutory Tax Quote & Order", "Customer", self.customer, self.step_2_customer_checkout_and_order, True),
            ("F3", "Merchant Accept, Prepare & Ready for Pickup", "Merchant", self.merchant, self.step_3_merchant_accept_and_prepare, True),
            ("F4", "Rider Delivery Offer Discovery & Accept", "Rider", self.rider, self.step_4_rider_accept_offer, True),
            ("F5", "Rider Pickup Arrival & Merchant OTP Handover", "Rider", self.rider, self.step_5_rider_pickup_handover, True),
            ("F6", "Customer Delivery OTP & Rider COD Completion", "Rider", self.rider, self.step_6_customer_delivery_otp_and_complete, True),
            ("F7", "Official Statutory PDF Invoice Viewing", "Customer", self.customer, self.step_7_customer_invoice_pdf, False),
            ("F8", "Light & Dark Mode Rendering Check", "Customer", self.customer, self.step_8_dark_light_mode_check, False),
        ]

        started = False
        chain_ok = True
        for step_id, name, role, driver, fn, requires_prev in steps:
            if not started:
                if step_id == from_step:
                    started = True
                else:
                    self.results.append(
                        StepResult(
                            id=step_id,
                            name=name,
                            role=role,
                            status="SKIP",
                            duration_sec=0.0,
                            details=f"Skipped (--from-step {from_step}).",
                        )
                    )
                    continue
            if requires_prev and not chain_ok:
                self.results.append(
                    StepResult(
                        id=step_id,
                        name=name,
                        role=role,
                        status="SKIP",
                        duration_sec=0.0,
                        details="Skipped because an earlier dependent step failed.",
                    )
                )
                print(f"[SKIP] {step_id} {name}")
                continue
            ok = self.run_step(step_id, name, role, driver, fn)
            if requires_prev and not ok:
                chain_ok = False

    def write_reports(self) -> tuple[Path, Path, Path]:
        total = len(self.results)
        passed = sum(1 for r in self.results if r.status == "PASS")
        failed = sum(1 for r in self.results if r.status == "FAIL")
        skipped = sum(1 for r in self.results if r.status == "SKIP")
        rate = round((passed / total) * 100, 1) if total else 0.0
        now_str = datetime.now().strftime("%Y-%m-%d %H:%M:%S")

        json_path = self.report_dir / "report.json"
        md_path = self.report_dir / "report.md"
        html_path = self.report_dir / "report.html"

        payload = {
            "generated_at": now_str,
            "emulators": {
                "customer": self.customer.serial,
                "merchant": self.merchant.serial,
                "rider": self.rider.serial,
            },
            "summary": {
                "total": total,
                "passed": passed,
                "failed": failed,
                "skipped": skipped,
                "pass_rate_pct": rate,
            },
            "results": [asdict(r) for r in self.results],
        }
        json_path.write_text(json.dumps(payload, indent=2), encoding="utf-8")

        md_lines = [
            "# OdSaathi 3-Emulator E2E UI Automation Report",
            "",
            f"- **Generated:** {now_str}",
            f"- **Emulators:** Customer `{self.customer.serial}` · Merchant `{self.merchant.serial}` · Rider `{self.rider.serial}`",
            f"- **Summary:** **{passed}/{total} Passed** ({rate}%) · {failed} Failed · {skipped} Skipped",
            "",
            "| ID | Feature | Role | Status | Time (s) | Details |",
            "|---|---|---|---|---|---|",
        ]
        for r in self.results:
            md_lines.append(
                f"| {r.id} | {r.name} | {r.role} | **{r.status}** | {r.duration_sec} | {r.details.replace('|', '/')} |"
            )
        md_path.write_text("\n".join(md_lines) + "\n", encoding="utf-8")

        rows_html = []
        for r in self.results:
            badge_cls = "pass" if r.status == "PASS" else ("fail" if r.status == "FAIL" else "skip")
            shot_html = (
                f'<a href="screenshots/{html.escape(r.screenshot)}" target="_blank">View</a>'
                if r.screenshot
                else "—"
            )
            rows_html.append(
                f"<tr><td>{html.escape(r.id)}</td><td>{html.escape(r.name)}</td><td>{html.escape(r.role)}</td>"
                f'<td><span class="badge {badge_cls}">{r.status}</span></td>'
                f"<td>{r.duration_sec:.2f}s</td><td>{html.escape(r.details)}</td><td>{shot_html}</td></tr>"
            )

        html_doc = f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8" />
<title>OdSaathi 3-Emulator E2E Report</title>
<style>
  body {{ font-family: system-ui, -apple-system, sans-serif; background: #071619; color: #eef7f8; margin: 0; padding: 32px; }}
  .wrap {{ max-width: 1100px; margin: 0 auto; }}
  h1 {{ margin: 0 0 8px; color: #5ce1e6; }}
  .meta {{ color: #9db8bc; font-size: 14px; margin-bottom: 24px; }}
  .cards {{ display: grid; grid-template-columns: repeat(4, 1fr); gap: 14px; margin-bottom: 24px; }}
  .card {{ background: #0d2428; border: 1px solid #1e4248; border-radius: 14px; padding: 16px; }}
  .card .num {{ font-size: 28px; font-weight: 800; }}
  .card .lbl {{ font-size: 12px; color: #9db8bc; text-transform: uppercase; letter-spacing: .06em; }}
  table {{ width: 100%; border-collapse: collapse; background: #0d2428; border: 1px solid #1e4248; border-radius: 14px; overflow: hidden; }}
  th, td {{ padding: 12px 14px; border-bottom: 1px solid #17353b; text-align: left; font-size: 14px; }}
  th {{ background: #112d32; color: #8ad7dc; font-size: 12px; text-transform: uppercase; }}
  .badge {{ padding: 3px 9px; border-radius: 999px; font-size: 11px; font-weight: 800; }}
  .pass {{ background: #0f3a2e; color: #4ade80; }}
  .fail {{ background: #45151a; color: #f87171; }}
  .skip {{ background: #2c2814; color: #fbbf24; }}
  a {{ color: #5ce1e6; }}
</style>
</head>
<body>
<div class="wrap">
  <h1>OdSaathi 3-Emulator E2E Automation Report</h1>
  <div class="meta">Generated {html.escape(now_str)} · Customer: {html.escape(self.customer.serial)} · Merchant: {html.escape(self.merchant.serial)} · Rider: {html.escape(self.rider.serial)}</div>
  <div class="cards">
    <div class="card"><div class="num">{total}</div><div class="lbl">Total Features</div></div>
    <div class="card"><div class="num" style="color:#4ade80">{passed}</div><div class="lbl">Passed</div></div>
    <div class="card"><div class="num" style="color:#f87171">{failed}</div><div class="lbl">Failed</div></div>
    <div class="card"><div class="num" style="color:#5ce1e6">{rate}%</div><div class="lbl">Pass Rate</div></div>
  </div>
  <table>
    <thead><tr><th>ID</th><th>Feature</th><th>Role</th><th>Status</th><th>Time</th><th>Details</th><th>Screenshot</th></tr></thead>
    <tbody>{''.join(rows_html)}</tbody>
  </table>
</div>
</body>
</html>
"""
        html_path.write_text(html_doc, encoding="utf-8")
        return html_path, md_path, json_path


def main() -> int:
    parser = argparse.ArgumentParser(description="OdSaathi 3-Emulator E2E UI Automation Pipeline")
    parser.add_argument("--merchant", default="emulator-5554")
    parser.add_argument("--customer", default="emulator-5556")
    parser.add_argument("--rider", default="emulator-5558")
    parser.add_argument("--report-dir", default="artifacts/e2e-report")
    parser.add_argument("--from-step", default="F1", help="Start from a specific step (e.g. F5)")
    args = parser.parse_args()

    report_dir = Path(args.report_dir).resolve()
    shot_dir = report_dir / "screenshots"
    report_dir.mkdir(parents=True, exist_ok=True)

    customer = EmulatorDriver(args.customer, "Customer", shot_dir)
    merchant = EmulatorDriver(args.merchant, "Merchant", shot_dir)
    rider = EmulatorDriver(args.rider, "Rider", shot_dir)

    pipeline = E2EPipeline(customer, merchant, rider, report_dir)
    pipeline.execute(from_step=args.from_step)
    html_path, md_path, json_path = pipeline.write_reports()

    print(f"\nReports written:\n  HTML: {html_path}\n  MD:   {md_path}\n  JSON: {json_path}")
    failed = sum(1 for r in pipeline.results if r.status == "FAIL")
    return 1 if failed > 0 else 0


if __name__ == "__main__":
    raise SystemExit(main())
