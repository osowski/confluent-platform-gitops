"""Checks for the Flink Platform Grafana dashboard ConfigMap (stdlib unittest only).

The dashboard JSON is embedded in a ConfigMap, so nothing parses it before
Grafana loads it. This test parses it and checks that the capacity panels
measure Flink containers, that every query honours the namespace variable,
and that the layout and the link to the per-job Flink dashboard hold together.

Run from the repository root:
    python3 -I -m unittest discover -s scripts/tests -v
"""

import json
import re
import unittest
from pathlib import Path

BASE = Path(__file__).resolve().parents[2] / "workloads/observability-resources/base"
DASHBOARD = BASE / "grafana-dashboard-flink-platform.yaml"
JOB_DASHBOARD = BASE / "grafana-dashboard.yaml"
KEY = "flink-platform-dashboard.json: |-\n"
JOB_KEY = "flink-dashboard.json: |-\n"

NAMESPACE_FILTER = 'namespace=~"$namespace"'
FLINK_CONTAINER = 'container="flink-main-container"'
SELECTOR = re.compile(r"\{[^{}]*\}")

# Capacity panels and what each one must measure.
ALLOCATED = "kube_pod_container_resource_requests"
IN_USE = "container_cpu_usage_seconds_total"
CAPACITY = {
    "Peak allocated cores": [ALLOCATED, "max_over_time(", "[$__range:"],
    "Allocated cores now": [ALLOCATED],
    "Peak cores in use": [IN_USE, "max_over_time(", "[$__range:"],
    "Cores in use now": [IN_USE],
    "Utilization now": [ALLOCATED, IN_USE],
    "Allocated and in-use cores": [ALLOCATED, IN_USE],
}


def load_dashboard(text, key=KEY):
    """Return the dashboard dict from the ConfigMap text."""
    head, sep, body = text.partition(key)
    if not sep:
        raise ValueError(f"{key.strip()!r} not found")
    lines = body.split("\n")
    indent = len(lines[0]) - len(lines[0].lstrip())
    return json.loads("\n".join(line[indent:] for line in lines))


def exprs(panels):
    """Yield (panel title, expr) for every query in panels."""
    for panel in panels:
        for target in panel.get("targets", []):
            if "expr" in target:
                yield panel["title"], target["expr"]


def overlaps(a, b):
    """True when two gridPos rectangles share any cell."""
    return (a["x"] < b["x"] + b["w"] and b["x"] < a["x"] + a["w"]
            and a["y"] < b["y"] + b["h"] and b["y"] < a["y"] + a["h"])


class FlinkPlatformDashboardTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.dashboard = load_dashboard(DASHBOARD.read_text())
        cls.panels = cls.dashboard["panels"]
        cls.by_title = {panel["title"]: panel for panel in cls.panels}

    def test_panel_ids_and_titles_are_unique(self):
        ids = [panel["id"] for panel in self.panels]
        self.assertEqual(len(ids), len(set(ids)), "duplicate panel ids")
        self.assertEqual(len(self.panels), len(self.by_title), "duplicate panel titles")

    def test_panels_do_not_overlap_and_fit_the_grid(self):
        for i, a in enumerate(self.panels):
            self.assertLessEqual(a["gridPos"]["x"] + a["gridPos"]["w"], 24, a["title"])
            for b in self.panels[i + 1:]:
                with self.subTest(a=a["title"], b=b["title"]):
                    self.assertFalse(overlaps(a["gridPos"], b["gridPos"]))

    def test_every_selector_filters_on_the_namespace_variable(self):
        for title, expr in exprs(self.panels):
            selectors = SELECTOR.findall(expr)
            self.assertTrue(selectors, f"{title}: no label selector in {expr}")
            for selector in selectors:
                with self.subTest(panel=title, selector=selector):
                    self.assertIn(NAMESPACE_FILTER, selector)

    def test_cpu_series_are_limited_to_flink_containers(self):
        for title, expr in exprs(self.panels):
            for selector in re.findall(rf"(?:{ALLOCATED}|{IN_USE})(\{{[^{{}}]*\}})?", expr):
                with self.subTest(panel=title):
                    self.assertIn(FLINK_CONTAINER, selector)

    def test_allocated_cores_count_cpu_requests_of_running_pods(self):
        for title, expr in exprs(self.panels):
            if ALLOCATED not in expr:
                continue
            with self.subTest(panel=title):
                self.assertIn('resource="cpu"', expr)
                # Joining to the Flink pod metrics already limits a query to
                # pods that are up and reporting.
                if "Status_JVM_CPU_Load" not in expr:
                    self.assertIn('kube_pod_status_phase{phase="Running"', expr)

    def test_capacity_panels_measure_what_their_titles_say(self):
        for title, fragments in CAPACITY.items():
            with self.subTest(panel=title):
                self.assertIn(title, self.by_title)
                queried = " ".join(expr for _, expr in exprs([self.by_title[title]]))
                for fragment in fragments:
                    self.assertIn(fragment, queried)

    def test_peak_allocated_is_the_maximum_of_the_allocated_series(self):
        # The minute samples can trail the series by up to a minute, so the
        # peak also takes the latest value and never reads below "now".
        peak = self.by_title["Peak allocated cores"]["targets"][0]["expr"]
        chart = self.by_title["Allocated and in-use cores"]["targets"][0]["expr"]
        series = chart.removesuffix(" or vector(0)")
        self.assertNotEqual(series, chart)
        sampled = f'label_replace(max_over_time(({series})[$__range:1m]), "at", "sampled", "", "")'
        latest = f'label_replace({series}, "at", "latest", "", "")'
        self.assertEqual(peak, f"max({sampled} or {latest})")

    def test_cores_in_use_count_running_pods_only(self):
        for title, expr in exprs(self.panels):
            if IN_USE not in expr or "Status_JVM_CPU_Load" in expr:
                continue
            with self.subTest(panel=title):
                self.assertIn('kube_pod_status_phase{phase="Running"', expr)

    def test_capacity_series_drop_to_zero_when_flink_pods_are_gone(self):
        fallback = {
            "Allocated cores now": " or vector(0)",
            "Cores in use now": " or vector(0)",
            "Utilization now": " or vector(0)",
            "Allocated and in-use cores": " or vector(0)",
            "Allocated cores by namespace": " or sum by (namespace) (0 * max_over_time(",
            "Cores in use by namespace": " or sum by (namespace) (0 * max_over_time(",
            "Allocated cores by component": " or sum by (component) (0 * max_over_time(",
        }
        for title, fragment in fallback.items():
            for _, expr in exprs([self.by_title[title]]):
                with self.subTest(panel=title):
                    self.assertIn(fragment, expr)

    def test_chart_legends_show_max_and_last(self):
        # "lastNotNull" renders as "Last *" and keeps showing a value for a
        # series that has ended.
        charts = [panel for panel in self.panels if panel["type"] == "timeseries"]
        self.assertTrue(charts)
        for panel in charts:
            with self.subTest(panel=panel["title"]):
                self.assertEqual(panel["options"]["legend"]["calcs"], ["max", "last"])

    def test_namespace_variable_defaults_to_all(self):
        (variable,) = self.dashboard["templating"]["list"]
        self.assertEqual(variable["name"], "namespace")
        self.assertTrue(variable["includeAll"])
        self.assertEqual(variable["allValue"], ".*")
        self.assertEqual(variable["current"]["value"], ["$__all"])

    def test_links_point_at_the_per_job_dashboard(self):
        job = load_dashboard(JOB_DASHBOARD.read_text(), JOB_KEY)
        self.assertNotEqual(self.dashboard["uid"], job["uid"])
        self.assertNotEqual(self.dashboard["title"], job["title"])
        names = {variable["name"] for variable in job["templating"]["list"]}
        urls = [link["url"] for link in self.dashboard["links"]]
        for override in self.by_title["Cluster inventory"]["fieldConfig"]["overrides"]:
            for prop in override["properties"]:
                if prop["id"] == "links":
                    urls += [link["url"] for link in prop["value"]]
        self.assertEqual(len(urls), 2)
        for url in urls:
            with self.subTest(url=url):
                self.assertTrue(url.startswith(f"/d/{job['uid']}/"))
                for name in re.findall(r"var-(\w+)=", url):
                    self.assertIn(name, names)

    def test_cluster_table_columns_match_its_queries(self):
        table = self.by_title["Cluster inventory"]
        refs = {target["refId"] for target in table["targets"]}
        for target in table["targets"]:
            self.assertTrue(target["instant"])
            self.assertEqual(target["format"], "table")
            self.assertIn("by (namespace, app)", target["expr"])
        (organize,) = [t for t in table["transformations"] if t["id"] == "organize"]
        renamed = organize["options"]["renameByName"]
        self.assertEqual({f"Value #{ref}" for ref in refs}, {k for k in renamed if k.startswith("Value #")})
        columns = set(renamed.values())
        for field in re.findall(r"__data\.fields\.(\w+)", json.dumps(table["fieldConfig"])):
            self.assertIn(field, columns)

    def test_load_dashboard_requires_key(self):
        with self.assertRaisesRegex(ValueError, "not found"):
            load_dashboard("data:\n  other.json: |-\n    {}\n")


if __name__ == "__main__":
    unittest.main()
