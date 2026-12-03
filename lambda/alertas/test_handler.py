"""Pruebas del formateo, sin red ni AWS: python -m unittest -v"""

import io
import json
import os
import unittest
import urllib.error
from pathlib import Path
from unittest import mock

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


def evento_con(mensaje):
    return {"Records": [{"Sns": {"Message": mensaje}}]}


def error_http(status):
    return urllib.error.HTTPError("https://discord.com", status, "error", {}, io.BytesIO())


class TestLambdaHandler(unittest.TestCase):
    """Se reemplaza el envio a Discord por un mock: no hay red."""

    def test_json_que_no_es_objeto_se_manda_como_texto(self):
        for mensaje in ("123", "[1, 2]", '"hola"', "texto suelto"):
            with mock.patch.object(handler, "enviar_a_discord", return_value=204) as enviar:
                self.assertEqual(handler.lambda_handler(evento_con(mensaje), None), {"enviados": 1})
                self.assertEqual(enviar.call_args.args[0]["content"], mensaje)

    def test_4xx_no_se_reintenta(self):
        with mock.patch.object(handler, "enviar_a_discord", side_effect=error_http(404)):
            self.assertEqual(handler.lambda_handler(evento_con("prueba"), None), {"enviados": 0})

    def test_5xx_y_429_se_reintentan(self):
        for status in (429, 500, 503):
            with mock.patch.object(handler, "enviar_a_discord", side_effect=error_http(status)):
                with self.assertRaises(urllib.error.HTTPError):
                    handler.lambda_handler(evento_con("prueba"), None)


if __name__ == "__main__":
    unittest.main()
