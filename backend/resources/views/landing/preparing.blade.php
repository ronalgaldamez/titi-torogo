@extends('layouts.public')
@section('content')
<div id="tl-torogo">
    @include('landing.header')
    <main class="tl-legal-page">
        <h1>Volvemos en unos minutos</h1>
        <p>Los pedidos desde la web no están disponibles en este momento.</p>
        <a class="tl-button" href="{{ route('landing') }}">Volver al inicio</a>
    </main>
</div>
@endsection
