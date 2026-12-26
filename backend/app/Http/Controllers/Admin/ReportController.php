<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\OrderReport;
use Illuminate\Contracts\View\View;
use Illuminate\Http\RedirectResponse;

class ReportController extends Controller
{
    /** Los abiertos primero; dentro de cada grupo, el más nuevo arriba. */
    public function index(): View
    {
        return view('admin.reports.index', [
            'reports' => OrderReport::query()
                ->with(['reporter:id,name,role', 'reported:id,name,role'])
                ->orderByRaw('resolved_at IS NOT NULL')->latest('id')->paginate(25),
        ]);
    }

    public function resolve(OrderReport $report): RedirectResponse
    {
        OrderReport::query()->whereKey($report->id)->whereNull('resolved_at')->update(['resolved_at' => now()]);

        return back()->with('status', "El reporte del pedido #{$report->order_id} quedó cerrado.");
    }
}
