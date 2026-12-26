<?php

namespace App\Http\Controllers\Admin;

use App\Enums\OrderStatus;
use App\Enums\UserRole;
use App\Http\Controllers\Controller;
use App\Models\Order;
use App\Models\User;
use App\Support\AccountEraser;
use App\Support\Money;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;
use Illuminate\View\View;

/**
 * Los clientes, vistos desde el administrador: la biblia lo pide como
 * "Lista de clientes".
 *
 * Tambien se le quita o devuelve el acceso, por ejemplo si lo reportaron en el
 * chat de un pedido (decidido con Ronald el 26/12/2026).
 *
 * Lo demas es lo que se necesita cuando un cliente llama: ver quien es,
 * donde vive y que pidio antes.
 */
class CustomerController extends Controller
{
    /**
     * GET /admin/clientes
     */
    public function index(): View
    {
        $customers = User::query()
            ->where('role', UserRole::Client->value)
            // withCount hace un COUNT en la misma consulta: sin esto serian 25
            // consultas mas, una por fila de la tabla.
            ->withCount('orders')
            ->orderBy('name')
            ->paginate(25);

        return view('admin.customers.index', [
            'customers' => $customers,
            'spent' => $this->spentByCustomer($customers->getCollection()),
        ]);
    }

    /**
     * GET /admin/clientes/{customer}
     */
    public function show(User $customer): View
    {
        // Un id que no sea de cliente da 404, igual que en motorizados: sin
        // esto, /admin/clientes/1 mostraria la cuenta del administrador.
        abort_unless($customer->hasRole(UserRole::Client), 404);

        $customer->load('addresses');

        $orders = $customer->orders()
            ->with('restaurant:id,name')
            ->orderByDesc('id')
            ->paginate(15);

        return view('admin.customers.show', [
            'customer' => $customer,
            'orders' => $orders,
            'spent' => $this->spentByCustomer(new Collection([$customer]))->get($customer->id, '0.00'),
        ]);
    }

    /**
     * POST /admin/clientes/{customer}/activar
     */
    public function toggle(Request $request, User $customer): RedirectResponse
    {
        // Se pide el estado final, no «cambialo»: una pagina vieja haria lo contrario.
        $active = (bool) $request->validate(['active' => ['required', 'boolean']])['active'];

        return DB::transaction(function () use ($customer, $active): RedirectResponse {
            // El mismo candado que usa OrderController al crear un pedido.
            $customer = User::query()->lockForUpdate()->findOrFail($customer->id);
            abort_unless($customer->hasRole(UserRole::Client) && ! AccountEraser::isErased($customer), 404);

            // Sin sesion no puede ver el PIN y el motorista no podria entregarle.
            $order = $active
                ? null
                : $customer->orders()->whereNotIn('status', OrderStatus::finalValues())->first();
            if ($order !== null) {
                return back()->with('error', "Tiene en curso el pedido #{$order->id}. Esperá a que termine o cancelalo, y después desactivá la cuenta.");
            }

            $customer->is_active = $active;
            $customer->save();

            // Cierra la sesion en todos sus telefonos y navegadores.
            if (! $active) {
                $customer->tokens()->delete();
            }

            return back()->with('status', $active
                ? "«{$customer->name}» quedó activo: puede volver a entrar y pedir."
                : "«{$customer->name}» quedó desactivado: se cerró su sesión y no puede entrar ni pedir.");
        });
    }

    /**
     * Cuanto lleva gastado cada cliente, sumado con bcmath.
     *
     * POR QUE NO SE USA withSum: el dinero en este proyecto NUNCA pasa por
     * float, y una suma que vuelve como float puede traer ese centavo fantasma
     * que despues no cuadra. Se traen los totales y se suman con Money, que usa
     * bcadd.
     *
     * Solo se cuentan los pedidos ENTREGADOS: es la plata que de verdad entro.
     * Un pedido cancelado o rechazado no es gasto de nadie.
     *
     * @param  Collection<int, User>  $customers
     * @return Collection<int, string>
     */
    private function spentByCustomer(Collection $customers): Collection
    {
        if ($customers->isEmpty()) {
            return new Collection;
        }

        return Order::query()
            ->whereIn('user_id', $customers->pluck('id'))
            ->where('status', OrderStatus::Delivered->value)
            ->get(['user_id', 'total'])
            ->groupBy('user_id')
            ->map(fn (Collection $orders): string => Money::add(
                ...$orders->pluck('total')->all(),
            ));
    }
}
