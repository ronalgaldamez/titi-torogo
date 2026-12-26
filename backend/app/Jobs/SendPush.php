<?php

namespace App\Jobs;

use App\Support\OrderPush;
use Google\Auth\Credentials\ServiceAccountCredentials;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Laravel\Sanctum\PersonalAccessToken;

/** Un aviso a un teléfono. Va uno por trabajo para que un reintento no repita los demás. */
class SendPush implements ShouldQueue
{
    use Queueable;

    public int $tries = 3;

    /** @var array<int, int> */
    public array $backoff = [5, 30];

    public function __construct(
        public readonly string $fid,
        public readonly ?int $orderId,
        public readonly string $channel,
        public readonly string $title,
        public readonly string $body,
        public readonly int $expiresAt,
        public readonly bool $whenOpen = false,
    ) {}

    public function handle(): void
    {
        $seconds = $this->expiresAt - now()->getTimestamp();
        if ($seconds <= 0) {
            return;
        }

        $credentials = json_decode(file_get_contents(config('services.fcm.credentials')), true, flags: JSON_THROW_ON_ERROR);

        $response = Http::withToken($this->accessToken($credentials))->timeout(10)->post(
            "https://fcm.googleapis.com/v1/projects/{$credentials['project_id']}/messages:send",
            ['message' => [
                'fid' => $this->fid,
                'notification' => ['title' => $this->title, 'body' => $this->body],
                'data' => ['order_id' => (string) $this->orderId, 'when_open' => $this->whenOpen ? '1' : ''],
                'android' => [
                    'priority' => 'HIGH',
                    'ttl' => "{$seconds}s",
                    // El mismo tag que usa la app: así un pedido ocupa un solo aviso, aparte del de sus mensajes.
                    'notification' => [
                        'channel_id' => $this->channel,
                        'tag' => match (true) {
                            $this->orderId === null => 'sesion',
                            $this->channel === OrderPush::CHAT => "mensaje-{$this->orderId}",
                            default => "pedido-{$this->orderId}",
                        },
                    ],
                ],
            ]],
        );

        // La app se desinstaló o Firebase dio de baja la instalación.
        if ($response->json('error.details.0.errorCode') === 'UNREGISTERED') {
            PersonalAccessToken::query()->where('fid', $this->fid)->update(['fid' => null]);

            return;
        }

        // Google rechazó el permiso guardado: el reintento pide uno nuevo.
        if (in_array($response->status(), [401, 403], true)) {
            Cache::forget('fcm-access-token');
        }

        $response->throw();
    }

    /**
     * @param  array<string, string>  $credentials
     */
    private function accessToken(array $credentials): string
    {
        // Google lo da por una hora.
        return Cache::remember('fcm-access-token', 3000, fn () => (new ServiceAccountCredentials(
            'https://www.googleapis.com/auth/firebase.messaging', $credentials,
        ))->fetchAuthToken()['access_token']);
    }
}
