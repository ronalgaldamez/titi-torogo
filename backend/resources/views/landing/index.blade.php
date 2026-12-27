@extends('layouts.public')
@section('content')
<div id="tl-torogo">
    <section class="tl-hero" id="inicio">
        <img src="{{ $images['hero'] }}" @isset($srcsets['hero']) srcset="{{ $srcsets['hero'] }}" sizes="100vw" @endisset fetchpriority="high" alt="{{ $content['hero_image_alt'] }}">
        @include('landing.header')
        <div class="tl-wrap">
            <h1>{{ $content['hero_title'] }}<br>{{ $content['hero_accent'] }}</h1>
            <p>{{ $content['hero_description'] }}</p>
            <div class="tl-where">
                <h2>¿Dónde te lo llevamos?</h2>
                <div>
                    <a class="tl-button" href="{{ route('web.order') }}"><x-landing-icon name="crosshair" />Usar mi ubicación</a>
                    <a class="tl-button tl-soft" href="{{ route('web.order', ['mapa' => 1]) }}"><x-landing-icon name="map-pin" />Marcar en el mapa</a>
                </div>
                <small>Podés ver los restaurantes sin crear cuenta.</small>
            </div>
        </div>
    </section>
    <main>
        @if ($categories->isNotEmpty())
            <nav class="tl-wrap tl-categories" aria-label="Categorías">
                @foreach ($categories as $category)
                    <a href="{{ route('web.order', ['categoria' => $category->id]) }}">
                        <span>
                            @if ($category->icon_path)
                                <img src="{{ route('api.category.icon', $category->id) }}?v={{ sha1($category->icon_path) }}" alt="">
                            @else
                                <x-landing-icon :name="['burger' => 'hamburger', 'pizza' => 'pizza', 'coffee' => 'coffee'][$category->icon_key] ?? 'utensils'" />
                            @endif
                        </span>
                        {{ $category->name }}
                    </a>
                @endforeach
                <a href="{{ route('web.order') }}"><span><x-landing-icon name="grid" /></span>Ver todas</a>
            </nav>
        @endif

        @if ($restaurants->isNotEmpty())
            <section class="tl-wrap tl-section">
                <div class="tl-heading"><h2>Restaurantes de la zona</h2><a href="{{ route('web.order') }}">Ver todos →</a></div>
                <div class="tl-restaurants">
                    @foreach ($restaurants as $restaurant)
                        <a href="{{ route('web.order', ['buscar' => $restaurant['name']]) }}">
                            <span class="tl-photo">
                                @if ($restaurant['cover'])
                                    <img src="{{ $restaurant['cover'] }}" alt="" loading="lazy">
                                @else
                                    <x-landing-icon name="utensils" />
                                @endif
                                <b>{{ $restaurant['time'] }}</b>
                            </span>
                            <strong>{{ $restaurant['name'] }}</strong>
                            <small>{{ $restaurant['categories'] }}</small>
                        </a>
                    @endforeach
                </div>
            </section>
        @endif

        <section class="tl-wrap tl-section" id="como">
            <h2>{{ $content['how_heading'] }}</h2>
            <div class="tl-steps">
                @foreach (['map-pin', 'shopping-bag', 'cash'] as $icon)
                    <article>
                        <span><x-landing-icon :name="$icon" /></span>
                        <div>
                            <h3>{{ $content['step_'.$loop->iteration.'_name'] }}</h3>
                            <p>{{ $content['step_'.$loop->iteration.'_text'] }}</p>
                        </div>
                    </article>
                @endforeach
            </div>
        </section>

        <section class="tl-story" id="historia">
            <div class="tl-wrap">
                <img src="{{ $images['story'] }}" @isset($srcsets['story']) srcset="{{ $srcsets['story'] }}" sizes="(max-width: 820px) 100vw, 50vw" @endisset alt="{{ $content['story_image_alt'] }}" loading="lazy">
                <div>
                    <h2>{{ $content['story_title'] }}<br>{{ $content['story_accent'] }}</h2>
                    <p>{{ $content['story_text'] }}</p>
                    <a class="tl-button tl-dark" href="{{ route('web.order') }}">Ver restaurantes</a>
                </div>
            </div>
        </section>

        <section class="tl-wrap tl-section tl-join" id="sumate">
            @foreach (['restaurant' => 'store', 'courier' => 'motorbike'] as $kind => $icon)
                <a href="mailto:{{ $content['contact_email'] }}?subject={{ rawurlencode($content[$kind.'_button']) }}">
                    <x-landing-icon :name="$icon" />
                    <h2>{{ $content[$kind.'_question'] }}</h2>
                    <p>{{ $content[$kind.'_description'] }}</p>
                    <strong>{{ $content[$kind.'_button'] }} →</strong>
                </a>
            @endforeach
        </section>

        <section class="tl-wrap tl-section tl-faq">
            <h2>Preguntas frecuentes</h2>
            @foreach (['faq_app', 'faq_2', 'faq_3', 'faq_4'] as $key)
                <details><summary>{{ $content[$key.'_question'] }}<x-landing-icon name="plus" /></summary><p>{{ $content[$key.'_answer'] }}</p></details>
            @endforeach
        </section>
        <p class="tl-wrap tl-stores"><x-landing-icon name="phone" />{{ $content['stores_note'] }}</p>
    </main>
    @include('landing.footer')
</div>
@endsection
