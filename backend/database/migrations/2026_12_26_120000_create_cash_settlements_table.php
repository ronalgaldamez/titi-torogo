<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // Una fila por cada vez que se movió efectivo: lo que entregó un
        // motorista (courier_id) o lo que se le pagó a un local (restaurant_id).
        Schema::create('cash_settlements', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('courier_id')->nullable()->constrained('users')->restrictOnDelete();
            $table->foreignId('restaurant_id')->nullable()->constrained()->restrictOnDelete();
            $table->foreignId('admin_id')->constrained('users')->restrictOnDelete();
            $table->decimal('amount', 10, 2);
            $table->timestamps();
        });

        Schema::table('orders', function (Blueprint $table): void {
            $table->foreignId('courier_settlement_id')->nullable()->index()
                ->constrained('cash_settlements')->restrictOnDelete();
            $table->foreignId('restaurant_settlement_id')->nullable()->index()
                ->constrained('cash_settlements')->restrictOnDelete();
        });
    }

    public function down(): void
    {
        Schema::table('orders', function (Blueprint $table): void {
            // SQLite no deja quitar una columna que todavía tiene índice.
            $table->dropIndex(['courier_settlement_id']);
            $table->dropIndex(['restaurant_settlement_id']);
            $table->dropConstrainedForeignId('courier_settlement_id');
            $table->dropConstrainedForeignId('restaurant_settlement_id');
        });
        Schema::dropIfExists('cash_settlements');
    }
};
