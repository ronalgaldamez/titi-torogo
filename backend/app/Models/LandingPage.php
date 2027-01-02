<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class LandingPage extends Model
{
    /** Anchos en píxeles en que se entregan las fotos subidas: celular y computadora. */
    public const IMAGE_WIDTHS = [900, 1600];

    protected $fillable = ['slug'];

    protected function casts(): array
    {
        return ['content' => 'array', 'images' => 'array'];
    }

    public static function defaults(): array
    {
        return collect(config('landing.sections'))->flatMap(
            fn (array $fields) => collect($fields)->map(fn (array $field) => $field[1]),
        )->all();
    }

    public static function current(): self
    {
        return static::where('slug', 'home')->first() ?? new static(['slug' => 'home']);
    }

    /** El banner del Inicio de la app: content trae title, restaurant_id e is_active; images, photo. */
    public static function banner(): self
    {
        return static::where('slug', 'banner')->first() ?? (new static)->forceFill(['slug' => 'banner']);
    }

    public function texts(): array
    {
        $defaults = static::defaults();
        $texts = array_replace($defaults, $this->content ?? []);
        $texts['contact_email'] = $texts['contact_email'] ?: $defaults['contact_email'];

        return $texts;
    }

    public function imageUrls(): array
    {
        return collect(config('landing.images'))->map(function (array $image, string $slot): string {
            $path = $this->images[$slot] ?? null;

            return $path ? route('landing.image', ['slot' => $slot, 'v' => sha1($path)]) : asset($image['default']);
        })->all();
    }

    /** Las versiones de cada foto subida, para que el navegador baje solo la que necesita. */
    public function imageSrcsets(): array
    {
        return collect($this->images)->filter()->map(fn (string $path, string $slot): string => collect(self::IMAGE_WIDTHS)
            ->map(fn (int $width): string => route('landing.image', ['slot' => $slot, 'v' => sha1($path), 'w' => $width])." {$width}w")
            ->join(', '))->all();
    }

    public static function resizedPath(string $path, int $width): string
    {
        return "{$path}.{$width}.webp";
    }

    /** La foto original y sus versiones, para borrarlas juntas. */
    public static function imageFiles(string $path): array
    {
        return [$path, ...array_map(fn (int $width): string => self::resizedPath($path, $width), self::IMAGE_WIDTHS)];
    }
}
