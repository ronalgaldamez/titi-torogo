<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('personal_access_tokens', function (Blueprint $table): void {
            // El id de la instalación en Firebase (FID), que es a donde se manda el aviso.
            // Vive en la sesión: al cerrarla o revocarla, el teléfono deja de recibir avisos.
            $table->string('fid')->nullable()->index();
        });
    }

    public function down(): void
    {
        Schema::table('personal_access_tokens', function (Blueprint $table): void {
            $table->dropIndex(['fid']);
            $table->dropColumn('fid');
        });
    }
};
