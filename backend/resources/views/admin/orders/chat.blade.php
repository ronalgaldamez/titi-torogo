@if ($order->messages->isNotEmpty() || $order->reports->isNotEmpty())
    <div class="rounded-2xl bg-white p-6 shadow-sm" id="chat">
        <h2 class="text-sm font-bold">Chat entre el cliente y el motorizado</h2>

        @foreach ($order->reports as $report)
            <div class="mt-3 rounded-xl bg-yellow/20 p-4 text-sm">
                <p class="font-bold">
                    {{ $report->reporter->name }} reportó: {{ \App\Models\OrderReport::REASONS[$report->reason] }}
                    · {{ $report->resolved_at ? 'cerrado' : 'sin revisar' }}
                </p>
                @if ($report->details)<p class="mt-1 whitespace-pre-wrap break-words">{{ $report->details }}</p>@endif
            </div>
        @endforeach

        <ol class="mt-4 space-y-3">
            @forelse ($order->messages as $message)
                <li class="text-sm">
                    <span class="font-semibold text-navy">{{ $message->sender->name }}</span>
                    <span class="text-xs text-navy/50">
                        · {{ $message->sender_id === $order->user_id ? 'cliente' : 'motorizado' }}
                        · {{ $message->created_at->format('d/m/Y h:i A') }}
                    </span>
                    <p class="whitespace-pre-wrap break-words text-navy/80">{{ $message->body }}</p>
                </li>
            @empty
                <li class="text-sm text-navy/60">No hay mensajes guardados.</li>
            @endforelse
        </ol>
    </div>
@endif
