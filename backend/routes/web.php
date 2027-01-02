<?php

use App\Http\Controllers\Admin\AuthController;
use App\Http\Controllers\Admin\CashController;
use App\Http\Controllers\Admin\CourierController;
use App\Http\Controllers\Admin\CustomerController;
use App\Http\Controllers\Admin\DashboardController;
use App\Http\Controllers\Admin\OrderController;
use App\Http\Controllers\Admin\PasswordController;
use App\Http\Controllers\Admin\ReportController;
use App\Http\Controllers\Admin\RestaurantController;
use App\Http\Controllers\Admin\SettingsController;
use App\Http\Controllers\Admin\RestaurantCategoryController;
use App\Http\Controllers\Admin\TwoFactorController;
use Illuminate\Support\Facades\Route;
use App\Http\Controllers\LandingController;
use App\Http\Controllers\Admin\LandingPageController;
use App\Http\Controllers\Admin\BackupController;

/*
|--------------------------------------------------------------------------
| Panel de administracion (web)
|--------------------------------------------------------------------------
|
| Es la ultima pieza del MVP (PASO 7 de la biblia).
|
| A diferencia de la API —que se autentica con tokens de Sanctum, porque la
| consume una app movil— el panel usa la SESION de Laravel: es una pagina web
| que se abre en el navegador de la compu, no en el telefono.
|
*/

Route::get('/', [LandingController::class, 'index'])->name('landing');
Route::get('/pedir', [LandingController::class, 'order'])->name('web.order');
Route::get('/informacion/{document}', [LandingController::class, 'legal'])
    ->whereIn('document', ['privacidad', 'terminos', 'cookies', 'eliminar-cuenta'])->name('landing.legal');
Route::get('/web/banner', [LandingController::class, 'banner'])->name('banner.image');
Route::get('/web/imagenes/{slot}', [LandingController::class, 'image'])->whereIn('slot', array_keys(config('landing.images')))->name('landing.image');

Route::prefix('admin')->group(function (): void {
    // ---------------------- Sin sesion: el login ----------------------

    Route::middleware('guest')->group(function (): void {
        // OJO CON EL NOMBRE: es 'login' a secas y no 'admin.login' a proposito.
        // El middleware 'auth' de Laravel redirige a la ruta llamada 'login'
        // cuando alguien sin sesion entra a una ruta protegida, y busca
        // exactamente ese nombre.
        Route::get('/login', [AuthController::class, 'showLogin'])->name('login');

        // 10 intentos por minuto por correo + IP. Sin esto, alguien podria
        // probar miles de contrasenas contra la cuenta del administrador.
        Route::post('/login', [AuthController::class, 'login'])
            ->middleware('throttle:10,1')
            ->name('login.attempt');
        Route::get('/codigo', [AuthController::class, 'showCode'])->name('login.code');
        Route::post('/codigo', [AuthController::class, 'code'])
            ->middleware('throttle:10,1')
            ->name('login.code.attempt');

        Route::get('/olvide', [PasswordController::class, 'showForgot'])->name('admin.password.forgot');
        Route::post('/olvide', [PasswordController::class, 'sendCode'])
            ->middleware('throttle:password-code')
            ->name('admin.password.send');
        Route::get('/contrasena-nueva', [PasswordController::class, 'showReset'])->name('admin.password.reset');
        Route::post('/contrasena-nueva', [PasswordController::class, 'reset'])
            ->middleware('throttle:10,1')
            ->name('admin.password.update');
    });

    // ---------------------- Con sesion: el panel ----------------------

    // 'auth.session' cierra las demas sesiones cuando cambia la contrasena.
    Route::middleware(['auth', 'auth.session', 'admin'])->group(function (): void {
        Route::get('/seguridad', [TwoFactorController::class, 'index'])->name('admin.security.index');
        Route::post('/seguridad', [TwoFactorController::class, 'store'])->middleware('throttle:10,1')->name('admin.security.store');
        Route::delete('/seguridad', [TwoFactorController::class, 'destroy'])->name('admin.security.destroy');
        Route::get('/respaldos', [BackupController::class, 'index'])->name('admin.backups.index');
        Route::post('/respaldos', [BackupController::class, 'store'])->middleware('throttle:5,1')->name('admin.backups.store');
        Route::put('/respaldos/programacion', [BackupController::class, 'update'])->middleware('throttle:10,1')->name('admin.backups.update');
        Route::get('/respaldos/{backup}/descargar', [BackupController::class, 'download'])->middleware('throttle:10,1')->name('admin.backups.download');
        Route::get('/pagina-web', [LandingPageController::class, 'edit'])->name('admin.landing.edit');
        Route::put('/pagina-web', [LandingPageController::class, 'update'])->middleware('throttle:30,1')->name('admin.landing.update');
        Route::get('/', [DashboardController::class, 'index'])
            ->name('admin.dashboard');

        Route::post('/logout', [AuthController::class, 'logout'])
            ->name('admin.logout');

        // ------------------------- Restaurantes -------------------------

        Route::get('/categorias', [RestaurantCategoryController::class, 'index'])->name('admin.categories.index');
        Route::get('/categorias/crear', [RestaurantCategoryController::class, 'create'])->name('admin.categories.create');
        Route::post('/categorias', [RestaurantCategoryController::class, 'store'])->name('admin.categories.store');
        Route::get('/categorias/{category}/editar', [RestaurantCategoryController::class, 'edit'])->name('admin.categories.edit');
        Route::put('/categorias/{category}', [RestaurantCategoryController::class, 'update'])->name('admin.categories.update');

        Route::get('/restaurantes', [RestaurantController::class, 'index'])
            ->name('admin.restaurants.index');
        Route::get('/restaurantes/crear', [RestaurantController::class, 'create'])
            ->name('admin.restaurants.create');
        Route::post('/restaurantes', [RestaurantController::class, 'store'])
            ->name('admin.restaurants.store');
        Route::get('/restaurantes/{restaurant}/editar', [RestaurantController::class, 'edit'])
            ->name('admin.restaurants.edit');
        Route::put('/restaurantes/{restaurant}', [RestaurantController::class, 'update'])
            ->name('admin.restaurants.update');

        // Activar/desactivar: un POST y no un PATCH porque es un boton de un
        // formulario del navegador, sin JavaScript de por medio.
        Route::post('/restaurantes/{restaurant}/activar', [RestaurantController::class, 'toggle'])
            ->name('admin.restaurants.toggle');

        // -------------------------- Motorizados --------------------------

        Route::get('/motorizados', [CourierController::class, 'index'])
            ->name('admin.couriers.index');
        Route::get('/motorizados/crear', [CourierController::class, 'create'])
            ->name('admin.couriers.create');
        Route::post('/motorizados', [CourierController::class, 'store'])
            ->name('admin.couriers.store');
        Route::get('/motorizados/{courier}/editar', [CourierController::class, 'edit'])
            ->name('admin.couriers.edit');
        Route::put('/motorizados/{courier}', [CourierController::class, 'update'])
            ->name('admin.couriers.update');
        Route::post('/motorizados/{courier}/activar', [CourierController::class, 'toggle'])
            ->name('admin.couriers.toggle');

        // ---------------------------- Pedidos ----------------------------

        Route::get('/pedidos', [OrderController::class, 'index'])
            ->name('admin.orders.index');
        Route::get('/pedidos/{order}', [OrderController::class, 'show'])
            ->name('admin.orders.show');

        Route::post('/pedidos/{order}/verificar-entrega', [OrderController::class, 'verifyDelivery'])
            ->name('admin.orders.verify-delivery');
        Route::post('/pedidos/{order}/cancelar', [OrderController::class, 'cancel'])
            ->name('admin.orders.cancel');
        Route::post('/pedidos/{order}/motorizado', [OrderController::class, 'assignCourier'])
            ->name('admin.orders.assign');
        Route::post('/pedidos/{order}/liberar', [OrderController::class, 'releaseCourier'])
            ->name('admin.orders.release');

        // ---------------------------- Reportes ----------------------------

        Route::get('/reportes', [ReportController::class, 'index'])
            ->name('admin.reports.index');
        Route::post('/reportes/{report}/cerrar', [ReportController::class, 'resolve'])
            ->name('admin.reports.resolve');

        // ---------------------------- Efectivo ----------------------------

        Route::get('/efectivo', [CashController::class, 'index'])
            ->name('admin.cash.index');
        Route::post('/efectivo/motorizados/{courier}', [CashController::class, 'receive'])
            ->name('admin.cash.receive');
        Route::post('/efectivo/restaurantes/{restaurant}', [CashController::class, 'pay'])
            ->withTrashed()->name('admin.cash.pay');

        // ---------------------------- Clientes ----------------------------

        Route::get('/clientes', [CustomerController::class, 'index'])
            ->name('admin.customers.index');
        Route::get('/clientes/{customer}', [CustomerController::class, 'show'])
            ->name('admin.customers.show');
        Route::post('/clientes/{customer}/activar', [CustomerController::class, 'toggle'])
            ->name('admin.customers.toggle');

        // -------------------------- Configuracion --------------------------

        Route::get('/configuracion', [SettingsController::class, 'index'])
            ->name('admin.settings.index');
        Route::put('/configuracion/banner', [SettingsController::class, 'updateBanner'])
            ->middleware('throttle:30,1')->name('admin.settings.banner');
        Route::post('/configuracion/{zone}', [SettingsController::class, 'update'])
            ->name('admin.settings.update');
    });
});
