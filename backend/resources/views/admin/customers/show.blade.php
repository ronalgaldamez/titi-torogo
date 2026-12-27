@extends('layouts.panel')

@section('title', 'Cliente')

@section('content')

    <div class="flex flex-wrap items-center justify-between gap-4">
        <div>
            <h1 class="text-2xl font-extrabold">{{ $customer->name }}</h1>
            <p class="mt-1 text-sm text-navy/60">
                {{ $customer->email }} · cliente desde {{ $customer->created_at->format('d/m/Y') }} ·
                <span class="font-semibold">${{ $spent }}</span> gastado
            </p>
        </div>

        <a href="{{ route('admin.customers.index') }}"
           class="rounded-full bg-white px-4 py-2 text-sm font-semibold text-navy shadow-sm transition hover:bg-teal-soft">
            Volver
        </a>
    </div>

    <div class="mt-6 grid gap-6 lg:grid-cols-3">

        {{-- --------------------------- Sus pedidos --------------------------- --}}
        <div class="lg:col-span-2">
            <div class="rounded-2xl bg-white p-6 shadow-sm">
                <h2 class="text-sm font-bold">Sus pedidos</h2>

                @if ($orders->isEmpty())
                    <p class="mt-3 text-sm text-navy/60">Todavía no pidió nada.</p>
                @else
                    <table class="mt-4 w-full text-left text-sm">
                        <thead class="text-xs uppercase tracking-wide text-navy/50">
                            <tr>
                                <th class="pb-2 font-bold">#</th>
                                <th class="pb-2 font-bold">Cuándo</th>
                                <th class="pb-2 font-bold">Restaurante</th>
                                <th class="pb-2 font-bold">Estado</th>
                                <th class="pb-2 font-bold text-right">Total</th>
                            </tr>
                        </thead>
                        <tbody>
                            @foreach ($orders as $order)
                                <tr class="border-t border-navy/5">
                                    <td class="py-2">
                                        <a href="{{ route('admin.orders.show', $order) }}"
                                           class="font-bold text-teal-deep underline">
                                            {{ $order->id }}
                                        </a>
                                    </td>
                                    <td class="py-2 text-xs text-navy/70">{{ $order->created_at->format('d/m H:i') }}</td>
                                    <td class="py-2 text-navy/80">{{ $order->restaurant?->name ?? '—' }}</td>
                                    <td class="py-2 text-navy/70">{{ $order->status->label() }}</td>
                                    <td class="py-2 text-right font-semibold text-navy">${{ $order->total }}</td>
                                </tr>
                            @endforeach
                        </tbody>
                    </table>

                    <div class="mt-4">
                        {{ $orders->links() }}
                    </div>
                @endif
            </div>
        </div>

        {{-- ------------------------- Donde vive ------------------------- --}}
        <div>
            <div class="rounded-2xl bg-white p-6 shadow-sm">
                <h2 class="text-sm font-bold">Sus direcciones</h2>

                @if ($customer->addresses->isEmpty())
                    <p class="mt-3 text-sm text-navy/60">No tiene direcciones guardadas.</p>
                @else
                    <div class="mt-3 space-y-3">
                        @foreach ($customer->addresses as $address)
                            <div class="rounded-xl bg-background p-4">
                                <div class="text-sm font-bold text-navy">
                                    {{ $address->label }}
                                    @if ($address->is_default)
                                        <span class="ml-1 rounded-full bg-teal-soft px-2 py-0.5 text-xs font-bold text-teal-deep">
                                            principal
                                        </span>
                                    @endif
                                </div>
                                <div class="mt-1 text-xs text-navy/70">{{ $address->address }}</div>
                                @if ($address->reference)
                                    <div class="mt-1 text-xs text-navy/50">{{ $address->reference }}</div>
                                @endif
                            </div>
                        @endforeach
                    </div>
                @endif
            </div>

            <div class="mt-6 rounded-2xl bg-white p-6 shadow-sm">
                <h2 class="text-sm font-bold">Estado de la cuenta</h2>
                @if (\App\Support\AccountEraser::isErased($customer))
                    <p class="mt-1 text-sm text-navy/60">El cliente eliminó su cuenta. No se puede activar.</p>
                @else
                    <p class="mt-1 text-sm text-navy/60">
                        @if ($customer->is_active)
                            Puede entrar y pedir.
                        @else
                            <strong>Desactivada:</strong> no puede entrar ni pedir.
                        @endif
                    </p>
                    <form method="POST" action="{{ route('admin.customers.toggle', $customer) }}" class="mt-4"
                          data-confirm-title="{{ $customer->is_active ? '¿Desactivar esta cuenta?' : '¿Activar esta cuenta?' }}"
                          data-confirm="{{ $customer->is_active
                              ? "{$customer->name} no podrá entrar ni pedir. Su historial se conserva y podés activarlo después."
                              : "{$customer->name} podrá volver a entrar y pedir." }}"
                          data-confirm-danger="{{ $customer->is_active ? 'true' : 'false' }}">
                        @csrf
                        <input type="hidden" name="active" value="{{ $customer->is_active ? 0 : 1 }}">
                        <button type="submit"
                                class="{{ $customer->is_active ? 'bg-coral' : 'bg-mint' }} rounded-xl px-6 py-3 font-bold text-white transition hover:opacity-90">
                            {{ $customer->is_active ? 'Desactivar' : 'Activar' }}
                        </button>
                    </form>
                @endif
            </div>
        </div>
    </div>

@endsection
