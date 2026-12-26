<h2 class="mt-8 text-lg font-extrabold">{{ $title }}</h2>
<div class="mt-3 rounded-2xl bg-white px-6 py-3 shadow-sm">
    @forelse ($rows as $row)
        @php
            $name = $row->$who->name;
            $amount = \App\Support\Money::add((string) $row->amount);
        @endphp
        <div class="flex flex-wrap items-center justify-between gap-3 border-navy/5 py-3 {{ $loop->last ? '' : 'border-b' }}">
            <div class="min-w-0">
                <p class="font-bold text-navy">{{ $name }}</p>
                <p class="text-xs text-navy/60">{{ $row->orders_count == 1 ? '1 pedido' : "{$row->orders_count} pedidos" }}</p>
            </div>
            <div class="flex flex-wrap items-center gap-3">
                <strong class="text-lg text-navy">${{ $amount }}</strong>
                @if (\App\Support\Money::isPositive($amount))
                    <form method="POST" action="{{ route($route, $row->$who) }}"
                          data-confirm="{{ strtr($confirm, [':amount' => $amount, ':name' => $name]) }}">
                        @csrf
                        <input type="hidden" name="amount" value="{{ $amount }}">
                        <button type="submit" class="rounded-full bg-navy px-4 py-2 text-xs font-bold text-white">{{ $action }}</button>
                    </form>
                @else
                    <span class="text-xs text-navy/60">Se descuenta de sus próximos pedidos</span>
                @endif
            </div>
        </div>
    @empty
        <p class="py-3 text-sm text-navy/60">{{ $empty }}</p>
    @endforelse
</div>
