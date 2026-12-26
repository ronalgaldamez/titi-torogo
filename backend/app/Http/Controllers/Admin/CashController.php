<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\CashSettlement;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Contracts\View\View;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;

/** Quién anda efectivo de ToroGo y cuánto hay que pagarle a cada local. */
class CashController extends Controller
{
    public function index(): View
    {
        return view('admin.cash.index', [
            'couriers' => CashSettlement::heldByCouriers()->with('courier:id,name')
                ->selectRaw('courier_id, COUNT(*) AS orders_count, SUM('.CashSettlement::COURIER_OWES.') AS amount')
                ->groupBy('courier_id')->orderByDesc('amount')->get(),
            'restaurants' => CashSettlement::dueToRestaurants()->with('restaurant')
                ->selectRaw('restaurant_id, COUNT(*) AS orders_count, SUM('.CashSettlement::RESTAURANT_GETS.') AS amount')
                ->groupBy('restaurant_id')->orderByDesc('amount')->get(),
            'history' => CashSettlement::query()->with(['courier:id,name', 'restaurant'])
                ->latest('id')->paginate(25),
        ]);
    }

    public function receive(Request $request, User $courier): RedirectResponse
    {
        $done = CashSettlement::receive($courier, $this->amount($request), $request->user());

        return $this->answer($done, "Recibiste \${$done?->amount} de {$courier->name}.");
    }

    public function pay(Request $request, Restaurant $restaurant): RedirectResponse
    {
        $done = CashSettlement::pay($restaurant, $this->amount($request), $request->user());

        return $this->answer($done, "Quedó pagado: \${$done?->amount} a {$restaurant->name}.");
    }

    /** El monto que estaba en pantalla: si cambió mientras tanto, no se guarda nada. */
    private function amount(Request $request): string
    {
        return $request->validate(['amount' => ['required', 'decimal:0,2']])['amount'];
    }

    private function answer(?CashSettlement $done, string $message): RedirectResponse
    {
        return $done === null
            ? back()->with('error', 'El monto cambió o ya estaba registrado. Revisá la cantidad y volvé a intentar.')
            : back()->with('status', $message);
    }
}
