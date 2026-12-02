"""Pruebas del formateo, sin red ni AWS: python -m unittest -v"""

import json
import os
import unittest
from pathlib import Path

import handler

EVENTOS = Path(__file__).parent / "eventos"


def alarma_de(archivo):
    evento = json.loads((EVENTOS / archivo).read_text(encoding="utf-8"))
    return json.loads(evento["Records"][0]["Sns"]["Message"])


class TestArmarMensaje(unittest.TestCase):
    def setUp(self):
        os.environ["AMBIENTE"] = "dev"
        os.environ["RUNBOOK_URL"] = "https://example.com/runbook"

    def campos(self, embed):
        return {c["name"]: c["value"] for c in embed["fields"]}

    def test_alarm_en_rojo_con_datos_minimos(self):
        embed = handler.armar_mensaje(alarma_de("alarma-ALARM.json"))["embeds"][0]
        self.assertEqual(embed["color"], 0xE74C3C)
        self.assertIn("ALARM", embed["title"])
        self.assertIn("tero-dev-catalog-sin-tareas", embed["title"])
        campos = self.campos(embed)
        self.assertEqual(campos["Ambiente"], "dev")
        self.assertEqual(campos["Servicio"], "catalog")
        self.assertEqual(campos["Estado"], "OK → ALARM")
        self.assertIn("us-east-2", campos["Ver la alarma"])
        self.assertIn("example.com/runbook", campos["Qué hacer"])

    def test_ok_en_verde(self):
        embed = handler.armar_mensaje(alarma_de("alarma-OK.json"))["embeds"][0]
        self.assertEqual(embed["color"], 0x2ECC71)
        self.assertEqual(self.campos(embed)["Estado"], "ALARM → OK")

    def test_recorta_textos_largos(self):
        alarma = alarma_de("alarma-ALARM.json")
        alarma["NewStateReason"] = "x" * 5000
        embed = handler.armar_mensaje(alarma)["embeds"][0]
        self.assertLessEqual(len(self.campos(embed)["Motivo"]), 1024)

    def test_sin_runbook_no_agrega_el_campo(self):
        del os.environ["RUNBOOK_URL"]
        embed = handler.armar_mensaje(alarma_de("alarma-ALARM.json"))["embeds"][0]
        self.assertNotIn("Qué hacer", self.campos(embed))


class TestValidarUrl(unittest.TestCase):
    def test_acepta_webhook_de_discord(self):
        url = "https://discord.com/api/webhooks/123/abc"
        self.assertEqual(handler.validar_url(url), url)

    def test_rechaza_otros_esquemas_y_hosts(self):
        for url in ("file:///etc/passwd", "http://discord.com/api/webhooks/1/a",
                    "https://evil.example.com/api/webhooks/1/a"):
            with self.assertRaises(ValueError):
                handler.validar_url(url)


if __name__ == "__main__":
    unittest.main()
