"""Patch only the local iOS build's resolved dependencies, after flutter pub get."""
import json
from pathlib import Path
import shutil
from urllib.parse import urljoin, urlsplit, unquote

config = Path(".dart_tool/package_config.json").resolve()
data = json.loads(config.read_text())
packages = {p["name"]: p for p in data["packages"]}


def patch(name, relative, transform):
    package = packages[name]
    uri = urlsplit(urljoin(config.as_uri(), package["rootUri"]))
    assert uri.scheme == "file"
    source = Path(unquote(uri.path))
    target = config.parent / "ios_instant" / name
    if source != target:
        shutil.copytree(source / "lib", target / "lib", dirs_exist_ok=True)
    path = target / "lib" / relative
    original = path.read_text()
    updated = transform(original)
    if original != updated:
        path.write_text(updated)
        package["rootUri"] = target.as_uri() + "/"
        print("iOS instant transitions:", name)


def route(text):
    # Keep the Cupertino back gesture and the route completion callbacks.
    old = "Duration get transitionDuration => const Duration(milliseconds: 300);"
    new = "Duration get transitionDuration => Duration.zero;"
    if old not in text and new not in text:
        raise RuntimeError("Review the GetX transition duration after upgrading get")
    return text.replace(old, new, 1)


def tabs(text):
    # Use the existing jumpToPage path, never pass zero to animateToPage.
    start = text.find("class _TabBarViewState ")
    if start < 0:
        return text
    body = text[start:]
    if "duration == Duration.zero" not in body or "_jumpToPage(" not in body:
        return text
    return text[:start] + body.replace(
        "final Duration duration = _controller!.animationDuration;",
        "final Duration duration = MediaQuery.disableAnimationsOf(context) "
        "? Duration.zero : _controller!.animationDuration;",
    )


patch("get", "get_navigation/src/routes/get_transition_mixin.dart", route)
patch("material_ui", "src/tabs.dart", tabs)
config.write_text(json.dumps(data, indent=2) + "\n")
