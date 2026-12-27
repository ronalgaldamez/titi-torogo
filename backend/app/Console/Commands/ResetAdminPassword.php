<?php

namespace App\Console\Commands;

use App\Enums\UserRole;
use App\Models\User;
use Illuminate\Console\Command;

/** La última salida: solo la puede correr quien entra al servidor. */
class ResetAdminPassword extends Command
{
    protected $signature = 'admin:clave';

    protected $description = 'Cambiar la contraseña del administrador y, si perdió el teléfono, apagar la app de códigos';

    public function handle(): int
    {
        $admin = User::query()->where('role', UserRole::Admin)->sole();
        $password = (string) $this->secret("Contraseña nueva para {$admin->email} (no se va a ver)");

        if (mb_strlen($password) < 12 || strlen($password) > 72) {
            $this->error('Tiene que tener entre 12 y 72 letras. No cambié nada.');

            return self::FAILURE;
        }
        if ($password !== $this->secret('Escribila otra vez')) {
            $this->error('No son iguales. No cambié nada.');

            return self::FAILURE;
        }

        $admin->replacePassword($password);
        // Sin descifrar: así también saca del apuro si cambió la APP_KEY.
        if ($admin->getRawOriginal('two_factor_secret') !== null
            && $this->confirm('¿También perdiste el teléfono y los códigos de respaldo?')) {
            $admin->clearTwoFactor();
        }
        $this->info('Listo: ya podés entrar al panel.');

        return self::SUCCESS;
    }
}
