#!/usr/bin/env python3
"""
Compose 1320x2868 (6.9-inch iPhone) App Store marketing posters from real iOS Simulator captures
across all 5 SubPulse locales (en-US, ja, de-DE, es-MX, zh-Hans).

Compliance guarantee (Apple Guideline 2.3.7):
Zero pricing figures, discounts, or "free / 無料 / kostenlos / gratis / 免费" wording in poster copy.
"""

from __future__ import annotations

import base64
import html
import subprocess
import sys
import tempfile
from pathlib import Path

CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
WIDTH = 1320
HEIGHT = 2868

# 6 posters per locale: (slug, raw_screen_key, badge, headline_lines, subtitle, glow_a, glow_b, pill_bg, pill_border)
POSTERS: dict[str, list[dict]] = {
    "en-US": [
        {
            "file": "01_stop_forgotten_trials.png",
            "screen": "01_overview",
            "badge": "TRIAL RADAR",
            "headline": ["Stop Paying for", "Forgotten Trials"],
            "subtitle": "Get timely local alerts before trial periods quietly turn into yearly charges.",
            "bg1": "#0F172A", "bg2": "#1E3A8A", "glow1": "rgba(249,115,22,0.34)", "glow2": "rgba(59,130,246,0.32)",
        },
        {
            "file": "02_scan_screenshots_ocr.png",
            "screen": "02_import",
            "badge": "ON-DEVICE OCR",
            "headline": ["Scan Screenshots", "in 5 Seconds"],
            "subtitle": "Import your Apple Subscriptions locally with Apple Vision — nothing leaves your iPhone.",
            "bg1": "#06221F", "bg2": "#0F3D5E", "glow1": "rgba(16,185,129,0.34)", "glow2": "rgba(37,99,235,0.28)",
        },
        {
            "file": "03_every_currency.png",
            "screen": "03_subscriptions",
            "badge": "MULTI-CURRENCY FX",
            "headline": ["Every Currency", "in One Calm View"],
            "subtitle": "Mix USD, JPY, EUR, GBP, and more into one clear monthly & yearly spend total.",
            "bg1": "#0B132B", "bg2": "#1D4ED8", "glow1": "rgba(56,189,248,0.30)", "glow2": "rgba(99,102,241,0.34)",
        },
        {
            "file": "04_renewal_alerts.png",
            "screen": "04_upcoming",
            "badge": "RENEWAL TIMELINE",
            "headline": ["Alerts 1, 3, 7 & 14", "Days Before Billing"],
            "subtitle": "See every upcoming charge in chronological order so renewals never surprise you.",
            "bg1": "#1C1326", "bg2": "#312E81", "glow1": "rgba(245,158,11,0.34)", "glow2": "rgba(139,92,246,0.30)",
        },
        {
            "file": "05_category_charts.png",
            "screen": "05_charts",
            "badge": "SPEND INSIGHTS",
            "headline": ["See Where Your", "Monthly Spend Goes"],
            "subtitle": "Instant category charts across AI tools, streaming, cloud, and music.",
            "bg1": "#0F172A", "bg2": "#3B0764", "glow1": "rgba(168,85,247,0.34)", "glow2": "rgba(37,99,235,0.30)",
        },
        {
            "file": "06_private_zero_bank.png",
            "screen": "06_settings",
            "badge": "100% ON-DEVICE",
            "headline": ["Zero Bank Login.", "100% Private."],
            "subtitle": "No cloud account, no tracking SDKs — stored privately on your iPhone with CSV export.",
            "bg1": "#091526", "bg2": "#1E293B", "glow1": "rgba(99,102,241,0.34)", "glow2": "rgba(14,165,233,0.28)",
        },
    ],
    "ja": [
        {
            "file": "01_stop_forgotten_trials.png",
            "screen": "01_overview",
            "badge": "解約忘れ防止レーダー",
            "headline": ["トライアルの解約忘れ、", "もう二度とゼロへ"],
            "subtitle": "自動更新の前にローカル通知でお知らせ。うっかり課金を確実に防ぎます。",
            "bg1": "#0F172A", "bg2": "#1E3A8A", "glow1": "rgba(249,115,22,0.34)", "glow2": "rgba(59,130,246,0.32)",
        },
        {
            "file": "02_scan_screenshots_ocr.png",
            "screen": "02_import",
            "badge": "端末内OCR読み取り",
            "headline": ["スクショから5秒で", "サブスク一括登録"],
            "subtitle": "Appleのサブスク画面を撮るだけ。端末内処理だから画像は一切外部送信されません。",
            "bg1": "#06221F", "bg2": "#0F3D5E", "glow1": "rgba(16,185,129,0.34)", "glow2": "rgba(37,99,235,0.28)",
        },
        {
            "file": "03_every_currency.png",
            "screen": "03_subscriptions",
            "badge": "マルチ通貨自動換算",
            "headline": ["円もドルも、月額を", "ひとつの画面で把握"],
            "subtitle": "日本円・米ドル・ユーロなど海外サービスもまとめて月額・年額へ自動換算。",
            "bg1": "#0B132B", "bg2": "#1D4ED8", "glow1": "rgba(56,189,248,0.30)", "glow2": "rgba(99,102,241,0.34)",
        },
        {
            "file": "04_renewal_alerts.png",
            "screen": "04_upcoming",
            "badge": "事前リマインダー",
            "headline": ["更新日の1・3・7・14日", "前にぴったり通知"],
            "subtitle": "もうすぐ請求される予定を時系列で一覧表示。余裕を持って見直せます。",
            "bg1": "#1C1326", "bg2": "#312E81", "glow1": "rgba(245,158,11,0.34)", "glow2": "rgba(139,92,246,0.30)",
        },
        {
            "file": "05_category_charts.png",
            "screen": "05_charts",
            "badge": "カテゴリ別グラフ",
            "headline": ["固定費の使いすぎを", "グラフでスッキリ可視化"],
            "subtitle": "AIツール・動画・音楽・クラウドなどカテゴリごとの毎月の負担が一目でわかります。",
            "bg1": "#0F172A", "bg2": "#3B0764", "glow1": "rgba(168,85,247,0.34)", "glow2": "rgba(37,99,235,0.30)",
        },
        {
            "file": "06_private_zero_bank.png",
            "screen": "06_settings",
            "badge": "完全オフライン保存",
            "headline": ["銀行連携・登録不要。", "100% 端末内保存"],
            "subtitle": "口座パスワードもクラウド同期も不要。いつでもCSVエクスポートできます。",
            "bg1": "#091526", "bg2": "#1E293B", "glow1": "rgba(99,102,241,0.34)", "glow2": "rgba(14,165,233,0.28)",
        },
    ],
    "de-DE": [
        {
            "file": "01_stop_forgotten_trials.png",
            "screen": "01_overview",
            "badge": "PROBEABO-RADAR",
            "headline": ["Schluss mit vergessenen", "Probeabos"],
            "subtitle": "Erhalte rechtzeitig lokale Erinnerungen, bevor sich Testabos still verlängern.",
            "bg1": "#0F172A", "bg2": "#1E3A8A", "glow1": "rgba(249,115,22,0.34)", "glow2": "rgba(59,130,246,0.32)",
        },
        {
            "file": "02_scan_screenshots_ocr.png",
            "screen": "02_import",
            "badge": "LOKALER OCR-SCAN",
            "headline": ["Abos per Screenshot", "in 5 Sekunden erfassen"],
            "subtitle": "Direkt auf dem iPhone mit Apple Vision ausgelesen — nichts wird hochgeladen.",
            "bg1": "#06221F", "bg2": "#0F3D5E", "glow1": "rgba(16,185,129,0.34)", "glow2": "rgba(37,99,235,0.28)",
        },
        {
            "file": "03_every_currency.png",
            "screen": "03_subscriptions",
            "badge": "MULTI-WÄHRUNG",
            "headline": ["Alle Währungen", "auf einen Blick"],
            "subtitle": "EUR, USD, GBP und JPY automatisch in klare Monats- und Jahreskosten umgerechnet.",
            "bg1": "#0B132B", "bg2": "#1D4ED8", "glow1": "rgba(56,189,248,0.30)", "glow2": "rgba(99,102,241,0.34)",
        },
        {
            "file": "04_renewal_alerts.png",
            "screen": "04_upcoming",
            "badge": "ABO-WECKER",
            "headline": ["Erinnerung 1, 3, 7 & 14", "Tage vor Abbuchung"],
            "subtitle": "Behalte alle anstehenden Verlängerungen chronologisch im Griff.",
            "bg1": "#1C1326", "bg2": "#312E81", "glow1": "rgba(245,158,11,0.34)", "glow2": "rgba(139,92,246,0.30)",
        },
        {
            "file": "05_category_charts.png",
            "screen": "05_charts",
            "badge": "AUSGABEN-DIAGRAMME",
            "headline": ["Wohin deine Fixkosten", "jeden Monat fließen"],
            "subtitle": "Klare Kategorie-Diagramme für KI-Tools, Streaming, Cloud und Musik.",
            "bg1": "#0F172A", "bg2": "#3B0764", "glow1": "rgba(168,85,247,0.34)", "glow2": "rgba(37,99,235,0.30)",
        },
        {
            "file": "06_private_zero_bank.png",
            "screen": "06_settings",
            "badge": "100 % LOKAL",
            "headline": ["Ohne Banklogin.", "100 % Privat."],
            "subtitle": "Kein Konto, kein Tracking — alle Daten bleiben auf deinem iPhone inkl. CSV-Export.",
            "bg1": "#091526", "bg2": "#1E293B", "glow1": "rgba(99,102,241,0.34)", "glow2": "rgba(14,165,233,0.28)",
        },
    ],
    "es-MX": [
        {
            "file": "01_stop_forgotten_trials.png",
            "screen": "01_overview",
            "badge": "RADAR DE PRUEBAS",
            "headline": ["Adiós a los cobros", "por pruebas olvidadas"],
            "subtitle": "Recibe alertas locales a tiempo antes de que tu periodo de prueba se renueve.",
            "bg1": "#0F172A", "bg2": "#1E3A8A", "glow1": "rgba(249,115,22,0.34)", "glow2": "rgba(59,130,246,0.32)",
        },
        {
            "file": "02_scan_screenshots_ocr.png",
            "screen": "02_import",
            "badge": "OCR EN TU IPHONE",
            "headline": ["Escanea capturas", "en 5 segundos"],
            "subtitle": "Importa tus Suscripciones de Apple localmente con Apple Vision sin subir imágenes.",
            "bg1": "#06221F", "bg2": "#0F3D5E", "glow1": "rgba(16,185,129,0.34)", "glow2": "rgba(37,99,235,0.28)",
        },
        {
            "file": "03_every_currency.png",
            "screen": "03_subscriptions",
            "badge": "MULTIMONEDA",
            "headline": ["Todas tus monedas", "en una sola vista"],
            "subtitle": "Combina USD, EUR, JPY y más divisas en un total mensual y anual súper claro.",
            "bg1": "#0B132B", "bg2": "#1D4ED8", "glow1": "rgba(56,189,248,0.30)", "glow2": "rgba(99,102,241,0.34)",
        },
        {
            "file": "04_renewal_alerts.png",
            "screen": "04_upcoming",
            "badge": "ALERTAS LOCALES",
            "headline": ["Avisos 1, 3, 7 y 14", "días antes del cargo"],
            "subtitle": "Visualiza tus próximos pagos en orden para cancelar a tiempo sin sorpresas.",
            "bg1": "#1C1326", "bg2": "#312E81", "glow1": "rgba(245,158,11,0.34)", "glow2": "rgba(139,92,246,0.30)",
        },
        {
            "file": "05_category_charts.png",
            "screen": "05_charts",
            "badge": "GRÁFICAS CLARAS",
            "headline": ["Descubre a dónde va", "tu gasto mensual"],
            "subtitle": "Desglose visual por categoría: IA, streaming, nube y música al instante.",
            "bg1": "#0F172A", "bg2": "#3B0764", "glow1": "rgba(168,85,247,0.34)", "glow2": "rgba(37,99,235,0.30)",
        },
        {
            "file": "06_private_zero_bank.png",
            "screen": "06_settings",
            "badge": "100 % EN TU IPHONE",
            "headline": ["Sin login bancario.", "100 % Privado."],
            "subtitle": "Sin cuentas en la nube ni rastreadores. Exporta tus datos a CSV cuando quieras.",
            "bg1": "#091526", "bg2": "#1E293B", "glow1": "rgba(99,102,241,0.34)", "glow2": "rgba(14,165,233,0.28)",
        },
    ],
    "zh-Hans": [
        {
            "file": "01_stop_forgotten_trials.png",
            "screen": "01_overview",
            "badge": "试用续费雷达",
            "headline": ["告别忘记取消", "自动续费的刺客"],
            "subtitle": "在试用期结束前发送本机提醒，不错过每一个退订窗口。",
            "bg1": "#0F172A", "bg2": "#1E3A8A", "glow1": "rgba(249,115,22,0.34)", "glow2": "rgba(59,130,246,0.32)",
        },
        {
            "file": "02_scan_screenshots_ocr.png",
            "screen": "02_import",
            "badge": "本机离线 OCR",
            "headline": ["截图 5 秒识别", "批量导入全部订阅"],
            "subtitle": "截取 Apple 订阅页即刻提取名称、金额与日期，图片绝不离开你的 iPhone。",
            "bg1": "#06221F", "bg2": "#0F3D5E", "glow1": "rgba(16,185,129,0.34)", "glow2": "rgba(37,99,235,0.28)",
        },
        {
            "file": "03_every_currency.png",
            "screen": "03_subscriptions",
            "badge": "多币种自动折算",
            "headline": ["海外与本地订阅", "统一汇率一眼看清"],
            "subtitle": "人民币、美元、日元、欧元混合管理，自动换算月度与年度总开销。",
            "bg1": "#0B132B", "bg2": "#1D4ED8", "glow1": "rgba(56,189,248,0.30)", "glow2": "rgba(99,102,241,0.34)",
        },
        {
            "file": "04_renewal_alerts.png",
            "screen": "04_upcoming",
            "badge": "自定义提前提醒",
            "headline": ["提前 1/3/7/14 天", "精准推送扣费预警"],
            "subtitle": "按时间轴排好近期即将扣款的账单，让你从容决定续订还是取消。",
            "bg1": "#1C1326", "bg2": "#312E81", "glow1": "rgba(245,158,11,0.34)", "glow2": "rgba(139,92,246,0.30)",
        },
        {
            "file": "05_category_charts.png",
            "screen": "05_charts",
            "badge": "分类支出图表",
            "headline": ["每笔固定开销去哪了", "图表一目了然"],
            "subtitle": "AI 工具、影音流媒体、云存储与音乐支出占比清晰呈现。",
            "bg1": "#0F172A", "bg2": "#3B0764", "glow1": "rgba(168,85,247,0.34)", "glow2": "rgba(37,99,235,0.30)",
        },
        {
            "file": "06_private_zero_bank.png",
            "screen": "06_settings",
            "badge": "纯本地零上传",
            "headline": ["零绑卡・零账号", "100% 本地隐私存储"],
            "subtitle": "无云端追踪、无第三方广告 SDK，随时一键导出 CSV 备份。",
            "bg1": "#091526", "bg2": "#1E293B", "glow1": "rgba(99,102,241,0.34)", "glow2": "rgba(14,165,233,0.28)",
        },
    ],
}

BANNED_WORDS = ("free", "無料", "kostenlos", "gratis", "免费", "$", "¥", "€", "discount", "off")


def render_poster(raw_png: Path, out_png: Path, spec: dict, locale: str) -> None:
    joined_copy = " ".join([spec["badge"], *spec["headline"], spec["subtitle"]]).lower()
    for word in BANNED_WORDS:
        assert word not in joined_copy, f"Guideline 2.3.7 guard triggered ({word}) in {locale}/{spec['file']}"

    b64 = base64.b64encode(raw_png.read_bytes()).decode("ascii")
    headline_html = "<br>".join(html.escape(line) for line in spec["headline"])
    font_family = {
        "ja": '"Hiragino Sans", "Hiragino Kaku Gothic ProN", -apple-system, sans-serif',
        "zh-Hans": '"PingFang SC", "Hiragino Sans GB", -apple-system, sans-serif',
    }.get(locale, '-apple-system, BlinkMacSystemFont, "SF Pro Display", sans-serif')
    headline_size = "96px" if locale in ("ja", "zh-Hans") else "104px"
    if locale in ("de-DE", "es-MX"):
        headline_size = "92px"

    doc = f"""<!doctype html>
<html>
<head>
<meta charset="utf-8">
<style>
  * {{ box-sizing: border-box; margin: 0; padding: 0; }}
  html, body {{
    width: {WIDTH}px;
    height: {HEIGHT}px;
    overflow: hidden;
    font-family: {font_family};
    background: linear-gradient(155deg, {spec["bg1"]} 0%, {spec["bg2"]} 100%);
    color: #FFFFFF;
    position: relative;
  }}
  .glow1 {{
    position: absolute;
    top: -120px; left: -120px;
    width: 980px; height: 980px;
    border-radius: 50%;
    background: radial-gradient(circle, {spec["glow1"]} 0%, rgba(0,0,0,0) 70%);
  }}
  .glow2 {{
    position: absolute;
    bottom: 120px; right: -160px;
    width: 1120px; height: 1120px;
    border-radius: 50%;
    background: radial-gradient(circle, {spec["glow2"]} 0%, rgba(0,0,0,0) 70%);
  }}
  .header {{
    position: relative;
    z-index: 2;
    padding: 128px 84px 0 84px;
    text-align: center;
    display: flex;
    flex-direction: column;
    align-items: center;
  }}
  .badge {{
    display: inline-block;
    padding: 15px 34px;
    border-radius: 999px;
    background: rgba(255, 255, 255, 0.10);
    border: 2px solid rgba(255, 255, 255, 0.22);
    font-size: 29px;
    font-weight: 700;
    letter-spacing: 2.2px;
    color: rgba(255, 255, 255, 0.94);
    margin-bottom: 42px;
    backdrop-filter: blur(12px);
  }}
  h1 {{
    font-size: {headline_size};
    line-height: 1.13;
    font-weight: 800;
    letter-spacing: -1.5px;
    color: #FFFFFF;
    text-shadow: 0 12px 36px rgba(0, 0, 0, 0.28);
    margin-bottom: 36px;
  }}
  .subtitle {{
    font-size: 40px;
    line-height: 1.42;
    font-weight: 500;
    color: rgba(255, 255, 255, 0.80);
    max-width: 1060px;
  }}
  .device-wrap {{
    position: absolute;
    left: 50%;
    bottom: -118px;
    transform: translateX(-50%);
    z-index: 3;
    width: 1054px;
    padding: 24px;
    border-radius: 132px;
    background: linear-gradient(160deg, #3A3F4B 0%, #171A21 48%, #2A2F3B 100%);
    box-shadow:
      0 42px 110px rgba(0, 0, 0, 0.58),
      0 0 0 3px rgba(255, 255, 255, 0.16) inset;
  }}
  .screen-mask {{
    width: 100%;
    border-radius: 108px;
    overflow: hidden;
    background: #0B1120;
    box-shadow: 0 0 0 4px #000000;
  }}
  .screen-mask img {{
    display: block;
    width: 100%;
    height: auto;
  }}
</style>
</head>
<body>
  <div class="glow1"></div>
  <div class="glow2"></div>
  <div class="header">
    <div class="badge">{html.escape(spec["badge"])}</div>
    <h1>{headline_html}</h1>
    <p class="subtitle">{html.escape(spec["subtitle"])}</p>
  </div>
  <div class="device-wrap">
    <div class="screen-mask">
      <img src="data:image/png;base64,{b64}" alt="screen" />
    </div>
  </div>
</body>
</html>"""

    with tempfile.NamedTemporaryFile("w", suffix=".html", delete=False, encoding="utf-8") as tf:
        tf.write(doc)
        html_path = Path(tf.name)

    try:
        out_png.parent.mkdir(parents=True, exist_ok=True)
        cmd = [
            CHROME,
            "--headless=new",
            "--disable-gpu",
            "--hide-scrollbars",
            "--force-device-scale-factor=1",
            f"--window-size={WIDTH},{HEIGHT}",
            f"--screenshot={out_png}",
            html_path.as_uri(),
        ]
        subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    finally:
        html_path.unlink(missing_ok=True)


def main() -> int:
    root = Path(__file__).resolve().parent.parent
    raw_root = root / "screenshots" / "raw-6.9-inch"
    out_root = root / "screenshots" / "appstore-posters"

    locales = sys.argv[1:] if len(sys.argv) > 1 else list(POSTERS.keys())
    for locale in locales:
        specs = POSTERS[locale]
        for spec in specs:
            raw_png = raw_root / locale / f"{spec['screen']}.png"
            if not raw_png.exists():
                raise FileNotFoundError(f"Missing raw simulator screenshot: {raw_png}")
            out_png = out_root / locale / spec["file"]
            render_poster(raw_png, out_png, spec, locale)
            print(f"Rendered {locale}/{spec['file']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
