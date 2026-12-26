{{-- La app de pedidos es la misma del teléfono, compilada para el navegador. --}}
<!doctype html>
<html lang="es-SV">
<head>
    <meta charset="utf-8">
    <base href="/pedir/">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <meta name="theme-color" content="#ffffff">
    <meta name="apple-mobile-web-app-title" content="ToroGo">
    <meta name="mobile-web-app-capable" content="yes">
    @include('partials.favicon')
    <link rel="manifest" href="{{ $app }}/manifest.json">
    <title>Pedir · ToroGo</title>
    <style>
        #cargando { position: fixed; inset: 0; display: grid; place-content: center; gap: 14px; text-align: center; font: 16px system-ui, sans-serif; color: #5f6672; }
        #cargando strong { font-size: 40px; letter-spacing: -2px; color: #052d3b; } #cargando b { color: #fc0; font-weight: 800; }
        flutter-view ~ #cargando, body:has(flutter-view) #cargando { display: none; }
    </style>
</head>
<body>
    <div id="cargando" role="status"><strong>toro<b>go</b></strong>Cargando los restaurantes…</div>
    <noscript>Para pedir desde la web, activá JavaScript en tu navegador.</noscript>
    <script>window.torogoConfig = { entrypointBaseUrl: @json($app.'/'), assetBase: @json($app.'/') };</script>
    <script src="{{ $app }}/flutter_bootstrap.js" async></script>
</body>
</html>
