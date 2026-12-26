@extends('layouts.panel')

@section('title', 'Efectivo')

@section('content')

    <h1 class="text-2xl font-extrabold">Efectivo</h1>
    <p class="mt-1 text-sm text-navy/60">
        El motorista cobra todo, se queda con su tarifa y la propina, y te entrega el resto. Con eso le pagás a cada restaurante.
    </p>

    @include('admin.cash.table', [
        'title' => '1. Lo que te tienen que entregar', 'empty' => 'Ningún motorista anda efectivo pendiente.',
        'rows' => $couriers, 'who' => 'courier', 'route' => 'admin.cash.receive', 'action' => 'Marcar como recibido',
        'confirm' => 'Confirmás que ya tenés en la mano $:amount de :name. No se puede deshacer.',
    ])

    @include('admin.cash.table', [
        'title' => '2. Lo que tenés que pagar', 'empty' => 'No le debés a ningún restaurante. Aquí aparece cuando un motorista te entrega el dinero.',
        'rows' => $restaurants, 'who' => 'restaurant', 'route' => 'admin.cash.pay', 'action' => 'Marcar como pagado',
        'confirm' => 'Confirmás que ya le pagaste $:amount a :name. No se puede deshacer.',
    ])

    <h2 class="mt-8 text-lg font-extrabold">Historial</h2>
    <div class="mt-3 rounded-2xl bg-white px-6 py-3 shadow-sm">
        @forelse ($history as $item)
            <div class="flex flex-wrap items-center justify-between gap-3 border-navy/5 py-3 {{ $loop->last ? '' : 'border-b' }} text-sm">
                <span class="text-navy">
                    {{ $item->courier_id ? "Te entregó {$item->courier->name}" : "Le pagaste a {$item->restaurant->name}" }}
                    <span class="text-xs text-navy/60">· {{ $item->created_at->format('d/m/Y h:i A') }}</span>
                </span>
                <strong class="text-navy">${{ $item->amount }}</strong>
            </div>
        @empty
            <p class="py-3 text-sm text-navy/60">Todavía no hay movimientos.</p>
        @endforelse
    </div>
    <div class="mt-4">{{ $history->links() }}</div>

@endsection
