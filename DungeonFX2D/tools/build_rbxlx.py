#!/usr/bin/env python3
"""
build_rbxlx.py
DungeonFX2D의 모든 Luau 스크립트와 pixelfx/CC0 아틀라스 데이터를
Roblox Studio에서 바로 열어 실행할 수 있는 DungeonFX2D/DungeonFX2D.rbxlx 파일로 패키징합니다.
"""

from pathlib import Path
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parent.parent
OUT_FILE = ROOT / "DungeonFX2D.rbxlx"

_ref_counter = 0


def next_ref() -> str:
    global _ref_counter
    _ref_counter += 1
    return f"DFX{_ref_counter:06X}"


def cdata_escape(text: str) -> str:
    return text.replace("]]>", "]]]]><![CDATA[>")


def read_luau(rel_path: str) -> str:
    return (ROOT / rel_path).read_text(encoding="utf-8")


def item_xml(
    class_name: str,
    name: str,
    props: list[str] | None = None,
    children: list[str] | None = None,
    indent: int = 1,
) -> str:
    pad = "\t" * indent
    p_pad = "\t" * (indent + 1)
    v_pad = "\t" * (indent + 2)

    lines = [
        f'{pad}<Item class="{class_name}" referent="{next_ref()}">',
        f"{p_pad}<Properties>",
        f'{v_pad}<string name="Name">{name}</string>',
    ]
    if props:
        for prop in props:
            lines.append(f"{v_pad}{prop}")
    lines.append(f"{p_pad}</Properties>")

    if children:
        lines.extend(children)

    lines.append(f"{pad}</Item>")
    return "\n".join(lines)


def script_item(
    class_name: str,
    name: str,
    rel_path: str,
    children: list[str] | None = None,
    indent: int = 2,
) -> str:
    source = cdata_escape(read_luau(rel_path))
    props = [f'<ProtectedString name="Source"><![CDATA[{source}]]></ProtectedString>']
    return item_xml(class_name, name, props=props, children=children, indent=indent)


def build() -> str:
    workspace = item_xml(
        "Workspace",
        "Workspace",
        children=[item_xml("Camera", "Camera", indent=2)],
        indent=1,
    )

    players = item_xml(
        "Players",
        "Players",
        props=['<bool name="CharacterAutoLoads">false</bool>'],
        indent=1,
    )

    shared_folder = item_xml(
        "Folder",
        "Shared",
        children=[
            script_item("ModuleScript", "Config", "src/shared/Config.luau", indent=3),
            script_item("ModuleScript", "EmbeddedSheets", "src/shared/EmbeddedSheets.luau", indent=3),
            script_item("ModuleScript", "SpriteManifest", "src/shared/SpriteManifest.luau", indent=3),
            script_item("ModuleScript", "Dungeons", "src/shared/Dungeons.luau", indent=3),
        ],
        indent=2,
    )
    replicated_storage = item_xml(
        "ReplicatedStorage",
        "ReplicatedStorage",
        children=[shared_folder],
        indent=1,
    )

    server_script_service = item_xml(
        "ServerScriptService",
        "ServerScriptService",
        children=[
            script_item("Script", "Server", "src/server/init.server.luau", indent=2),
        ],
        indent=1,
    )

    client_script = script_item(
        "LocalScript",
        "Client",
        "src/client/init.client.luau",
        children=[
            script_item("ModuleScript", "InputController", "src/client/InputController.luau", indent=4),
            script_item("ModuleScript", "SpriteRenderer", "src/client/SpriteRenderer.luau", indent=4),
            script_item("ModuleScript", "FxPlayer", "src/client/FxPlayer.luau", indent=4),
            script_item("ModuleScript", "DungeonEngine", "src/client/DungeonEngine.luau", indent=4),
            script_item("ModuleScript", "UIController", "src/client/UIController.luau", indent=4),
        ],
        indent=3,
    )

    starter_player = item_xml(
        "StarterPlayer",
        "StarterPlayer",
        children=[
            item_xml("StarterPlayerScripts", "StarterPlayerScripts", children=[client_script], indent=2),
            item_xml("StarterCharacterScripts", "StarterCharacterScripts", indent=2),
        ],
        indent=1,
    )

    header = (
        '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" '
        'version="4">'
    )
    parts = [
        header,
        "\t<External>null</External>",
        "\t<External>nil</External>",
        workspace,
        players,
        replicated_storage,
        server_script_service,
        starter_player,
        "</roblox>",
    ]
    return "\n".join(parts) + "\n"


def main() -> None:
    xml_text = build()
    OUT_FILE.write_text(xml_text, encoding="utf-8")

    tree = ET.parse(OUT_FILE)
    root = tree.getroot()
    scripts = [
        (item.attrib.get("class"), item.find("./Properties/string[@name='Name']").text)
        for item in root.findall(".//Item")
        if item.attrib.get("class") in ("Script", "LocalScript", "ModuleScript")
    ]
    print(f"Generated {OUT_FILE} ({OUT_FILE.stat().st_size} bytes)")
    print(f"Verified XML OK. Embedded {len(scripts)} scripts:")
    for cls, name in scripts:
        print(f"  - [{cls}] {name}")


if __name__ == "__main__":
    main()
