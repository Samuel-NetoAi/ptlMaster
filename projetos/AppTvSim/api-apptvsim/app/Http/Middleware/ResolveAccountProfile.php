<?php

namespace App\Http\Middleware;

use App\Models\AccountProfile;
use App\Services\Auth\AccountProfiles;
use App\Support\AccountProfileContext;
use Closure;
use Illuminate\Http\Request;

class ResolveAccountProfile
{
    public function handle(Request $request, Closure $next)
    {
        $context = app(AccountProfileContext::class);
        $context->profile = null;
        try {
            $id = $request->header('X-Profile');
            $context->profile = $id === null
                ? app(AccountProfiles::class)->primary($request->user())
                : AccountProfile::where('user_id', $request->user()->id)->where('uuid', $id)->firstOrFail();

            return $next($request);
        } finally {
            $context->profile = null;
        }
    }
}
