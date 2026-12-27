@extends('layouts.admin-guest')

@section('title', 'Código de tu teléfono')

@section('content')
    <span class="admin-overline">SEGUNDO PASO</span>
    <h2>Poné el código.</h2>
    <p>Abrí la app de códigos en tu teléfono y copiá los 6 números de ToroGo.</p>
    @if ($errors->any())<div role="alert" class="admin-notice admin-notice-error mt-5">{{ $errors->first() }}</div>@endif
    <form method="POST" action="{{ route('login.code.attempt') }}" class="space-y-5" data-skip-confirm>
        @csrf
        <div><label for="code" class="mb-2 block text-sm font-semibold">Código</label><input id="code" name="code" required autofocus maxlength="20" inputmode="numeric" autocomplete="one-time-code" aria-describedby="code-help" class="w-full rounded-xl border px-4 py-3"><p id="code-help" class="mt-2 text-sm text-navy/60">¿No tenés el teléfono? Poné uno de tus códigos de respaldo.</p></div>
        <button type="submit" class="admin-button">Entrar al administrador</button>
    </form>
    <a class="mt-5 text-sm font-semibold underline" href="{{ route('login') }}">Volver</a>
@endsection
