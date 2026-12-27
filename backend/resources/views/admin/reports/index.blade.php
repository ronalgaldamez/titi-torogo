@extends('layouts.panel')

@section('title', 'Reportes')

@section('content')

    <h1 class="text-2xl font-extrabold">Reportes</h1>
    <p class="mt-1 text-sm text-navy/60">
        Lo que clientes y motorizados reportaron en un pedido. Los chats se borran a los
        {{ \App\Models\OrderMessage::RETENTION_DAYS }} días; con un reporte abierto, se guardan.
    </p>

    @forelse ($reports as $report)
        <div class="mt-4 rounded-2xl bg-white p-6 shadow-sm">
            <div class="flex flex-wrap items-start justify-between gap-3">
                <div class="min-w-0">
                    <p class="font-bold text-navy">{{ \App\Models\OrderReport::REASONS[$report->reason] }}</p>
                    <p class="mt-1 text-sm text-navy/70">
                        {{ $report->reporter->name }} ({{ mb_strtolower($report->reporter->role->label()) }})
                        reportó a {{ $report->reported->name }} ({{ mb_strtolower($report->reported->role->label()) }})
                    </p>
                    <p class="mt-1 text-xs text-navy/50">
                        Pedido #{{ $report->order_id }} · {{ $report->created_at->format('d/m/Y h:i A') }}
                    </p>
                </div>
                <span class="rounded-full px-3 py-1 text-xs font-bold {{ $report->resolved_at ? 'bg-teal-soft text-teal-deep' : 'bg-yellow/30 text-navy' }}">
                    {{ $report->resolved_at ? 'Cerrado' : 'Sin revisar' }}
                </span>
            </div>

            @if ($report->details)
                <p class="mt-3 whitespace-pre-wrap break-words text-sm text-navy/80">{{ $report->details }}</p>
            @endif

            <div class="mt-4 flex flex-wrap gap-3">
                <a href="{{ route('admin.orders.show', $report->order_id) }}#chat"
                   class="rounded-full bg-teal-soft px-4 py-2 text-xs font-bold text-teal-deep transition hover:bg-teal hover:text-white">Ver el chat y el pedido</a>
                <a href="{{ $report->reported->hasRole(\App\Enums\UserRole::Courier)
                        ? route('admin.couriers.edit', $report->reported)
                        : route('admin.customers.show', $report->reported) }}"
                   class="rounded-full bg-teal-soft px-4 py-2 text-xs font-bold text-teal-deep transition hover:bg-teal hover:text-white">Ver la cuenta de {{ $report->reported->name }}</a>
                @if (! $report->resolved_at)
                    <form method="POST" action="{{ route('admin.reports.resolve', $report) }}"
                          data-confirm="El reporte queda cerrado y el chat se borra al cumplir 90 días.">
                        @csrf
                        <button type="submit" class="rounded-full bg-navy px-4 py-2 text-xs font-bold text-white">Marcar como cerrado</button>
                    </form>
                @endif
            </div>
        </div>
    @empty
        <div class="mt-6 rounded-2xl bg-white p-8 text-center shadow-sm">
            <p class="text-sm text-navy/60">No hay reportes.</p>
        </div>
    @endforelse

    <div class="mt-4">{{ $reports->links() }}</div>

@endsection
