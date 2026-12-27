@extends('layouts.admin-guest')

@section('title', 'Olvidé mi contraseña')

@section('content')
    <span class="admin-overline">RECUPERAR LA CUENTA</span>
    <h2>¿Olvidaste tu contraseña?</h2>
    <p>Te mandamos un código al correo. También vas a necesitar la app de códigos de tu teléfono o un código de respaldo.</p>
    @if ($errors->any())<div role="alert" class="admin-notice admin-notice-error mt-5">{{ $errors->first() }}</div>@endif
    <form method="POST" action="{{ route('admin.password.send') }}" class="space-y-5" data-skip-confirm>
        @csrf
        <div><label for="email" class="mb-2 block text-sm font-semibold">Correo de administrador</label><input id="email" name="email" type="email" required autocomplete="username" value="{{ old('email') }}" class="w-full rounded-xl border px-4 py-3"></div>
        <button type="submit" class="admin-button">Mandarme el código</button>
    </form>
    <a class="mt-5 text-sm font-semibold underline" href="{{ route('login') }}">Volver</a>
@endsection
