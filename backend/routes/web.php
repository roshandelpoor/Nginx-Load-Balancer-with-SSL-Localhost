<?php

use Illuminate\Support\Facades\Route;

Route::get('/', function () {
    $id = config('app.backend_id', '1');
    return response()->json(['run' . $id => true]);
});
