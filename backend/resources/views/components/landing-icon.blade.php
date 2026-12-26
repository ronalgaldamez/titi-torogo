@props(['name'])
@php
    $paths = [
        'crosshair' => ['M12 3v3m0 12v3M3 12h3m12 0h3M17 12a5 5 0 1 1-10 0 5 5 0 0 1 10 0'],
        'cash' => ['M3 7h18v10H3ZM14.500 12a2.500 2.500 0 1 1-5 0 2.500 2.500 0 0 1 5 0'],
        'phone' => ['M7 3h10v18H7ZM11 18h2'],
        'grid' => ['M4 4h6v6H4ZM14 4h6v6h-6ZM4 14h6v6H4ZM14 14h6v6h-6Z'],
        'plus' => ['M12 5v14M5 12h14'],
        'shopping-bag' => ['m6 2-3 4v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V6l-3-4ZM3 6h18M8 10a4 4 0 0 0 8 0'],
        'map-pin' => ['M20 10c0 6-8 12-8 12S4 16 4 10a8 8 0 1 1 16 0ZM15 10a3 3 0 1 1-6 0 3 3 0 0 1 6 0'],
        'utensils' => ['M4 2v7a3 3 0 0 0 6 0V2M7 2v20M20 2c-4 4-4 10 0 10V2Zm0 10v10'],
        'motorbike' => ['M10 17a4 4 0 1 1-8 0 4 4 0 0 1 8 0Zm12 0a4 4 0 1 1-8 0 4 4 0 0 1 8 0ZM6 17l4-7h5l3 7M9 10l-1-3H5m8 0h3l2 10M10 17h4'],
        'store' => ['M3 10V6l2-4h14l2 4v4M3 6h18M3 10a3 3 0 0 0 6 0 3 3 0 0 0 6 0 3 3 0 0 0 6 0M4 13v9h16v-9M9 22v-7h6v7'],
        'pizza' => ['M15 2c3 1 5 3 7 7L3 22 15 2ZM13 5c3 1 5 3 6 6M12 12h.01M8 17h.01'],
        'hamburger' => ['M3 9h18C20 1 4 1 3 9Zm-1 4h20M3 17h18v2a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2Z'],
        'coffee' => ['M18 8h2a3 3 0 1 1 0 6h-2M3 8h15v9a4 4 0 0 1-4 4H7a4 4 0 0 1-4-4ZM6 2v2m4-2v2m4-2v2'],
    ];
@endphp
<svg {{ $attributes }} width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
    @foreach ($paths[$name] ?? $paths['arrow-right'] as $path)<path d="{{ $path }}" />@endforeach
</svg>
