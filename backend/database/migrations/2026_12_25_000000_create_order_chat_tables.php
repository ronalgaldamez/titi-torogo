<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('order_messages', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('order_id')->constrained()->cascadeOnDelete();
            // Si se reasigna el pedido, el motorista nuevo no lee lo del anterior.
            $table->foreignId('courier_id')->constrained('users');
            $table->foreignId('sender_id')->constrained('users');
            $table->string('body', 500);
            $table->string('idempotency_key', 64);
            $table->timestamp('read_at')->nullable();
            $table->timestamp('created_at')->index();
            $table->index(['order_id', 'courier_id', 'id']);
            $table->unique(['order_id', 'sender_id', 'idempotency_key']);
        });

        Schema::create('order_reports', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('order_id')->constrained()->cascadeOnDelete();
            $table->foreignId('reporter_id')->constrained('users');
            $table->foreignId('reported_id')->constrained('users');
            $table->string('reason', 20);
            $table->string('details', 500)->nullable();
            $table->timestamp('resolved_at')->nullable()->index();
            $table->timestamps();
            $table->index('order_id');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('order_reports');
        Schema::dropIfExists('order_messages');
    }
};
