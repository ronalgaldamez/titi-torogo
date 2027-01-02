@extends('layouts.panel')

@section('title', 'Configuración')

@section('content')

    <div>
        <h1 class="text-2xl font-extrabold">Configuración</h1>
        <p class="mt-1 text-sm text-navy/60">Las tarifas de envío, la comisión de ToroGo y el banner del Inicio.</p>
    </div>
    @if ($errors->any())<div role="alert" class="admin-notice admin-notice-error mt-6">No se guardó. {{ $errors->first() }}</div>@endif

    {{--
        Este aviso no es decoracion: es la diferencia entre cambiar un precio
        hacia adelante y reescribir el pasado. Cada pedido guarda una copia de lo
        que costo, asi que el historial no se toca.
    --}}
    <div class="mt-6 rounded-2xl bg-yellow/20 p-5 text-sm text-navy/70">
        <span class="font-bold text-navy">Ojo con esto:</span>
        cambiar una tarifa afecta a los pedidos <strong>nuevos</strong>. Los pedidos ya hechos
        guardan una copia de lo que costaron ese día, así que sus cuentas y el historial no cambian.
    </div>

    @foreach ($zones as $zone)
        @php
            $puntos = count($zone->polygon['coordinates'][0] ?? []);
        @endphp

        <div class="mt-6 rounded-2xl bg-white p-6 shadow-sm">
            <div class="flex flex-wrap items-center justify-between gap-3">
                <div>
                    <h2 class="text-lg font-bold">{{ $zone->name }}</h2>
                    <p class="mt-1 text-xs text-navy/60">
                        Zona de cobertura con <strong>{{ $puntos }} puntos</strong> ·
                        {{ $zone->is_active ? 'activa' : 'inactiva' }} ·
                        el cliente paga hoy
                        <strong>${{ $totalToCustomer->get($zone->id, '0.00') }}</strong>
                    </p>
                </div>
            </div>

            <form method="POST" action="{{ route('admin.settings.update', $zone) }}"
                  class="mt-5 flex flex-wrap items-end gap-4 border-t border-navy/10 pt-5" data-confirm-title="¿Guardar las nuevas tarifas?" data-confirm="Las tarifas de {{ $zone->name }} se aplicarán a los pedidos nuevos. Los importes de pedidos anteriores se conservan.">
                @csrf

                <div>
                    <label for="courier_fee" class="mb-1 block text-sm font-semibold">
                        Para el motorizado
                    </label>
                    <input id="courier_fee" name="courier_fee" type="number" step="0.01" min="0"
                           value="{{ old('courier_fee', $zone->courier_fee) }}"
                           class="w-36 rounded-xl border border-navy/15 px-4 py-2.5 outline-none transition focus:border-teal focus:ring-2 focus:ring-teal/20">
                    @error('courier_fee')
                        <p class="mt-1 text-xs font-medium text-coral">{{ $message }}</p>
                    @enderror
                </div>

                <div>
                    <label for="platform_fee" class="mb-1 block text-sm font-semibold">
                        Para ToroGo
                    </label>
                    <input id="platform_fee" name="platform_fee" type="number" step="0.01" min="0"
                           value="{{ old('platform_fee', $zone->platform_fee) }}"
                           class="w-36 rounded-xl border border-navy/15 px-4 py-2.5 outline-none transition focus:border-teal focus:ring-2 focus:ring-teal/20">
                    @error('platform_fee')
                        <p class="mt-1 text-xs font-medium text-coral">{{ $message }}</p>
                    @enderror
                </div>

                <button type="submit"
                        class="rounded-xl bg-teal px-6 py-2.5 font-bold text-white transition hover:bg-teal-deep">
                    Guardar tarifas
                </button>
            </form>
        </div>
    @endforeach

    @php $photo = $banner->images['photo'] ?? null; @endphp
    <form method="POST" action="{{ route('admin.settings.banner') }}" enctype="multipart/form-data" id="banner"
          class="mt-6 max-w-xl space-y-5 rounded-2xl bg-white p-6 shadow-sm" data-confirm-title="¿Guardar el banner?" data-confirm="Si lo dejás encendido, los clientes lo verán en el Inicio de la app.">
        @csrf @method('PUT')
        <div>
            <h2 class="text-lg font-bold">Banner del Inicio</h2>
            <p class="mt-1 text-xs text-navy/60">Una foto con título, arriba en el Inicio de la app. Al tocarla se abre el restaurante. Solo se ve mientras ese restaurante está abierto.</p>
        </div>
        @if ($photo)
            <img src="{{ route('banner.image', ['v' => sha1($photo)]) }}" alt="Foto actual del banner" class="h-40 w-full rounded-xl object-cover">
        @endif
        <div>
            <label for="banner-photo" class="mb-1 block text-sm font-semibold">{{ $photo ? 'Cambiar la foto' : 'Foto' }}</label>
            <input id="banner-photo" name="photo" type="file" accept="image/jpeg,image/png,image/webp" @required(! $photo) aria-describedby="banner-photo-help" class="block w-full rounded-xl border border-navy/20 p-3 text-sm">
            <p id="banner-photo-help" class="mt-1 text-xs text-navy/60">Horizontal, el doble de ancho que de alto (1200 × 600). JPG, PNG o WebP de hasta 3 MB.</p>
            @error('photo')<p class="mt-1 text-xs font-medium text-coral">{{ $message }}</p>@enderror
        </div>
        <div>
            <label for="banner-title" class="mb-1 block text-sm font-semibold">Título</label>
            <input id="banner-title" name="title" required maxlength="60" placeholder="Ej: Hoy pupusas a 2x1" value="{{ old('title', $banner->content['title'] ?? '') }}" class="w-full rounded-xl border border-navy/15 px-4 py-2.5">
            @error('title')<p class="mt-1 text-xs font-medium text-coral">{{ $message }}</p>@enderror
        </div>
        <div>
            <label for="banner-restaurant" class="mb-1 block text-sm font-semibold">Restaurante que se abre</label>
            <select id="banner-restaurant" name="restaurant_id" required class="w-full rounded-xl border border-navy/15 bg-white px-4 py-2.5">
                <option value="">Elegí…</option>
                @foreach ($restaurants as $restaurant)
                    <option value="{{ $restaurant->id }}" @selected((int) old('restaurant_id', $banner->content['restaurant_id'] ?? 0) === $restaurant->id)>{{ $restaurant->name }}</option>
                @endforeach
            </select>
            @error('restaurant_id')<p class="mt-1 text-xs font-medium text-coral">{{ $message }}</p>@enderror
        </div>
        <input type="hidden" name="is_active" value="0">
        <label class="flex items-center gap-2 text-sm font-semibold"><input type="checkbox" name="is_active" value="1" @checked(old('is_active', $banner->content['is_active'] ?? true))> Mostrarlo en el Inicio</label>
        <button type="submit" class="rounded-xl bg-teal px-6 py-2.5 font-bold text-white transition hover:bg-teal-deep">Guardar banner</button>
    </form>

    {{--
        Lo que NO se edita aca, dicho de frente. Si no se explicara, alguien
        pasaria un buen rato buscando donde mover el mapa de la zona.
    --}}
    <div class="mt-6 rounded-2xl bg-white p-6 shadow-sm">
        <h2 class="text-sm font-bold">Lo que no se cambia desde acá</h2>
        <ul class="mt-2 space-y-1 text-sm text-navy/70">
            <li>
                · <strong>El mapa de la zona</strong>: son los {{ count($zones->first()?->polygon['coordinates'][0] ?? []) }}
                puntos que salen del archivo <code class="rounded bg-background px-1">zonas-de-envio.kml</code>.
                Se cambia ahí y se vuelve a correr el seeder, no escribiendo coordenadas a mano.
            </li>
            <li>
                · <strong>Los precios del menú</strong>: los pone cada restaurante desde su app, que es
                quien conoce su costo.
            </li>
        </ul>
    </div>

@endsection
