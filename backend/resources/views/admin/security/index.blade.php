@extends('layouts.panel')

@section('title', 'Seguridad')

@section('content')
    <div>
        <h1 class="text-2xl font-extrabold">Seguridad</h1>
        <p class="mt-1 text-sm text-navy/60">Para entrar hace falta la contraseña y un código de tu teléfono.</p>
    </div>

    @if ($errors->any())<div role="alert" class="admin-notice admin-notice-error mt-6">{{ $errors->first() }}</div>@endif

    <div class="mt-6 max-w-2xl rounded-2xl bg-white p-6 shadow-sm">
        @isset($codes)
            <h2 class="text-lg font-bold">Ya está activa. Guardá estos códigos en papel.</h2>
            <p class="mt-2 text-sm text-navy/70">Si perdés el teléfono, entrás con uno de estos. Cada uno sirve una sola vez y <strong>no los volvemos a mostrar</strong>.</p>
            <ul class="mt-5 grid grid-cols-2 gap-3 font-mono text-lg">
                @foreach ($codes as $code)<li>{{ $code }}</li>@endforeach
            </ul>
            <a class="admin-button mt-6 inline-block" href="{{ route('admin.dashboard') }}">Ya los guardé</a>
        @elseif (isset($secret))
            <h2 class="text-lg font-bold">Activar la app de códigos</h2>
            <ol class="mt-4 list-decimal space-y-5 pl-5 text-sm text-navy/70">
                <li>Instalá <strong>Google Authenticator</strong> en tu teléfono.</li>
                <li>
                    En la app tocá <strong>+</strong> y escaneá este dibujo.
                    <div class="my-3 w-fit rounded-xl bg-white p-2" role="img" aria-label="Código QR para la app de códigos">{!! $qr !!}</div>
                    <p>¿No podés escanear? Escribí esta clave en la app:<br><code class="break-all font-mono">{{ implode(' ', str_split($secret, 4)) }}</code></p>
                </li>
                <li>
                    <label for="code">Escribí los 6 números que te muestra la app.</label>
                    <form method="POST" action="{{ route('admin.security.store') }}" class="mt-3 flex flex-wrap items-end gap-4" data-skip-confirm>
                        @csrf
                        <input id="code" name="code" required maxlength="6" inputmode="numeric" autocomplete="one-time-code" class="w-36 rounded-xl border border-navy/15 px-4 py-2.5">
                        <button type="submit" class="admin-button">Activar</button>
                    </form>
                </li>
            </ol>
        @else
            <h2 class="text-lg font-bold">La app de códigos está activa</h2>
            <p class="mt-2 text-sm text-navy/70">Te {{ $left === 1 ? 'queda 1 código' : "quedan {$left} códigos" }} de respaldo.</p>
            <form method="POST" action="{{ route('admin.security.destroy') }}" class="mt-6 border-t border-navy/10 pt-5" data-confirm-title="¿Cambiar de teléfono?" data-confirm="El teléfono actual y los códigos de respaldo dejan de servir. Después escaneás un dibujo nuevo.">
                @csrf
                @method('DELETE')
                <h3 class="font-bold">Cambiar de teléfono o pedir códigos nuevos</h3>
                <label for="code" class="mt-2 mb-1 block text-sm">Código de la app o uno de respaldo</label>
                <div class="flex flex-wrap items-end gap-4">
                    <input id="code" name="code" required maxlength="20" inputmode="numeric" autocomplete="one-time-code" class="w-48 rounded-xl border border-navy/15 px-4 py-2.5">
                    <button type="submit" class="admin-button">Cambiar</button>
                </div>
            </form>
        @endisset
    </div>
@endsection
