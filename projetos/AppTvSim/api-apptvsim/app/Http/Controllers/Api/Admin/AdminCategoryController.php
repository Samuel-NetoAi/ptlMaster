<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Api\Admin\Concerns\AuthorizesCanalWrites;
use App\Http\Controllers\Controller;
use App\Models\Canal;
use App\Models\Category;
use App\Models\Content;
use App\Models\Scopes\PublishedScope;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;
use Illuminate\Validation\ValidationException;

class AdminCategoryController extends Controller
{
    use AuthorizesCanalWrites;

    public function index(Request $request): JsonResponse
    {
        $request->validate(['canal' => ['required', 'string']]);
        $canal = Canal::where('uuid', $request->query('canal'))->firstOrFail();
        if ($error = $this->assertCanReadCanal($canal->id, $request->user())) {
            return $error;
        }

        return response()->json(['data' => Category::where('canal_id', $canal->id)
            ->orderBy('display_order')->orderBy('id')->get()->map(fn ($item) => $this->format($item))]);
    }

    public function store(Request $request): JsonResponse
    {
        $request->validate(['canal' => ['required', 'string']]);
        $canal = $this->resolveCanalForWrite($request->input('canal'), $request->user());
        if ($canal instanceof JsonResponse) {
            return $canal;
        }
        $data = $this->validated($request, $canal->id);
        $category = new Category($data);
        $category->canal_id = $canal->id;
        $category->save();

        return response()->json(['data' => $this->format($category)], 201);
    }

    public function update(Request $request, string $uuid): JsonResponse
    {
        $category = Category::where('uuid', $uuid)->firstOrFail();
        if ($error = $this->assertCanWriteToCanal($category->canal_id, $request->user())) {
            return $error;
        }
        $data = $this->validated($request, $category->canal_id, $category);
        $request->validate([
            'content_uuids' => ['sometimes', 'array', 'max:1000'],
            'content_uuids.*' => ['required', 'uuid', 'distinct'],
        ]);
        $contents = null;
        if ($request->has('content_uuids')) {
            $uuids = $request->input('content_uuids');
            $contents = Content::withoutGlobalScope(PublishedScope::class)
                ->where('canal_id', $category->canal_id)->excludingShorts()
                ->whereIn('uuid', $uuids)->get()->keyBy('uuid');
            if ($contents->count() !== count($uuids)) {
                throw ValidationException::withMessages(['content_uuids' => 'Selecione títulos existentes deste canal.']);
            }
        }
        DB::transaction(function () use ($category, $data, $contents, $request) {
            $category->update($data);
            if ($contents !== null) {
                $links = [];
                foreach ($request->input('content_uuids') as $order => $uuid) {
                    $links[$contents[$uuid]->id] = ['display_order' => $order];
                }
                // Inclui rascunhos; sincroniza somente esta categoria.
                $category->contents()->withoutGlobalScope(PublishedScope::class)->sync($links);
            }
        });

        return response()->json(['data' => $this->format($category)]);
    }

    private function validated(Request $request, int $canalId, ?Category $category = null): array
    {
        // Slug é identidade estável: renomear a editoria não quebra links.
        $name = $request->input('name');
        if (is_string($name)) {
            $request->merge(['name' => trim($name)]);
        }
        if ($category === null && is_string($name)) {
            $request->merge(['slug' => Str::slug($name).'-'.$canalId]);
        }
        $data = $request->validate([
            'name' => ['required', 'string', 'max:100'],
            'slug' => [$category ? 'sometimes' : 'required', 'string', 'max:120',
                Rule::unique('categories', 'slug')->ignore($category?->id)],
            'display_order' => ['required', 'integer', 'min:0', 'max:100000'],
            'is_active' => ['required', 'boolean'],
            'home_role' => ['sometimes', Rule::in(['hero', 'highlights', 'theme', 'navigation'])],
        ]);
        if ($category) {
            unset($data['slug']);
        }

        return $data;
    }

    private function format(Category $category): array
    {
        return ['id' => $category->id, 'uuid' => $category->uuid, 'name' => $category->name,
            'slug' => $category->slug, 'display_order' => $category->display_order,
            'is_active' => $category->is_active, 'home_role' => $category->home_role ?? 'theme',
            'contents' => $category->contents()->withoutGlobalScope(PublishedScope::class)
                ->excludingShorts()->get()->map(fn ($content) => [
                    'id' => $content->uuid, 'title' => $content->title, 'type' => $content->type,
                    'thumbnail_url' => $content->thumbnail_url, 'is_published' => $content->is_published,
                ])->values()];
    }
}
