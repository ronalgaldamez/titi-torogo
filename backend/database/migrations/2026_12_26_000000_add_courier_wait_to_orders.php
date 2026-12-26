<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('orders', function (Blueprint $table): void {
            // Desde cuándo espera motorista, ya con la comida lista. Null = no está esperando.
            $table->timestamp('courier_wait_since')->nullable()->index();
            // Cuántos avisos de esa espera ya salieron (ver Order::COURIER_WAIT_SECONDS).
            $table->unsignedSmallInteger('courier_wait_step')->default(0);
        });
    }

    public function down(): void
    {
        Schema::table('orders', function (Blueprint $table): void {
            $table->dropIndex(['courier_wait_since']);
            $table->dropColumn(['courier_wait_since', 'courier_wait_step']);
        });
    }
};
