@extends('layouts.admin-guest')

@section('title', 'Entrar')

@section('content')
    <span class="admin-overline">BIENVENIDO DE NUEVO</span>
    <h2>Entrá a tu panel.</h2>
    <p>Administrá ToroGo desde donde estés.</p>
    @if ($errors->any())<div role="alert" class="admin-notice admin-notice-error mt-5">{{ $errors->first() }}</div>@endif
    <form method="POST" action="{{ route('login.attempt') }}" class="space-y-5" data-skip-confirm>
        @csrf
        <div><label for="email" class="mb-2 block text-sm font-semibold">Correo electrónico</label><input id="email" name="email" type="email" required autocomplete="username" value="{{ old('email') }}" class="w-full rounded-xl border px-4 py-3"></div>
        <div><label for="password" class="mb-2 block text-sm font-semibold">Contraseña</label><div class="admin-password-field"><input id="password" name="password" type="password" required autocomplete="current-password" class="w-full rounded-xl border px-4 py-3"><button type="button" id="admin-show-password" class="admin-password-toggle" aria-controls="password" aria-pressed="false">Mostrar</button></div></div>
        <label class="flex items-center gap-2 text-sm text-navy/70"><input type="checkbox" name="remember" value="1" class="h-4 w-4">Mantener la sesión abierta</label>
        <button type="submit" class="admin-button">Entrar al administrador</button>
    </form>
    <a class="mt-5 text-sm font-semibold underline" href="{{ route('admin.password.forgot') }}">Olvidé mi contraseña</a>
@endsection
