<!DOCTYPE html>
<html lang="es" data-admin-theme="original">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>@yield('title') · ToroGo</title>
    @include('partials.favicon')
    @vite(['resources/css/app.css'])
    @include('admin.partials.assets')
</head>
<body class="admin-app admin-login-page">
    <section class="admin-login-brand" aria-label="ToroGo Administración">
        @include('admin.partials.logo')
        <div class="admin-login-message"><span class="admin-overline">TODO EN SU LUGAR</span><h1>Una operación<br>bien llevada.</h1><p>Tu equipo, tus negocios y cada entrega. El control está de tu lado.</p></div>
        <footer>Hecho para mover lo nuestro.</footer>
    </section>
    <main class="admin-login-form-area">
        <div class="admin-login-appearance">@include('admin.partials.appearance')</div>
        @yield('content')
        <footer><span>Solo para administradores</span><span>El Salvador</span></footer>
    </main>
    <p id="admin-submit-status" class="admin-submit-status" role="status" aria-live="polite" hidden>Procesando. Esperá un momento…</p>
</body>
</html>
