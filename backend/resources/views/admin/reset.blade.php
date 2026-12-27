@extends('layouts.admin-guest')

@section('title', 'Contraseña nueva')

@section('content')
    <span class="admin-overline">RECUPERAR LA CUENTA</span>
    <h2>Poné tu contraseña nueva.</h2>
    <p>Si {{ $email }} es la cuenta de administrador y tiene activa la app de códigos, ya te mandamos un correo. Vence en 15 minutos.</p>
    @if ($errors->any())<div role="alert" class="admin-notice admin-notice-error mt-5">{{ $errors->first() }}</div>@endif
    <form method="POST" action="{{ route('admin.password.update') }}" class="space-y-5" data-skip-confirm>
        @csrf
        <input type="email" autocomplete="username" value="{{ $email }}" readonly hidden>
        <div><label for="mail_code" class="mb-2 block text-sm font-semibold">Código del correo</label><input id="mail_code" name="mail_code" required maxlength="6" inputmode="numeric" autocomplete="off" value="{{ old('mail_code') }}" class="w-full rounded-xl border px-4 py-3"></div>
        <div><label for="code" class="mb-2 block text-sm font-semibold">Código de la app o de respaldo</label><input id="code" name="code" required maxlength="20" inputmode="numeric" autocomplete="one-time-code" class="w-full rounded-xl border px-4 py-3"></div>
        <div><label for="password" class="mb-2 block text-sm font-semibold">Contraseña nueva</label><div class="admin-password-field"><input id="password" name="password" type="password" required minlength="12" maxlength="72" autocomplete="new-password" aria-describedby="password-help" class="w-full rounded-xl border px-4 py-3"><button type="button" id="admin-show-password" class="admin-password-toggle" aria-controls="password" aria-pressed="false">Mostrar</button></div><p id="password-help" class="mt-2 text-sm text-navy/60">12 letras o más.</p></div>
        <div><label for="password_confirmation" class="mb-2 block text-sm font-semibold">Escribila otra vez</label><input id="password_confirmation" name="password_confirmation" type="password" required minlength="12" maxlength="72" autocomplete="new-password" class="w-full rounded-xl border px-4 py-3"></div>
        <button type="submit" class="admin-button">Cambiar contraseña y entrar</button>
    </form>
    <a class="mt-5 text-sm font-semibold underline" href="{{ route('admin.password.forgot') }}">Pedir otro código</a>
@endsection
