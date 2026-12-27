"""يبني apps/albari/index.html من tools/albari/albari.html (المصدر الواحد نفسه لصفحة Claude والموقع والتطبيق)."""
import pathlib
here = pathlib.Path(__file__).resolve().parent
src = (here / 'albari.html').read_text('utf-8')
head = ('<!doctype html><html lang="ar" dir="rtl"><head><meta charset="utf-8">'
 '<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"><meta name="robots" content="noindex">'
 '<meta name="theme-color" content="#150e08"><link rel="icon" href="icon-192.png"><link rel="apple-touch-icon" href="icon-192.png"><link rel="manifest" href="manifest.webmanifest">'
 '<style>html{background:#150e08}body{margin:0}[hidden]{display:none!important}:root{padding:env(safe-area-inset-top,0) 0 0}</style></head><body>')
(here.parents[1] / 'apps/albari/index.html').write_text(head + src + '</body></html>', 'utf-8')
