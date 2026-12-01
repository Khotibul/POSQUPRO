<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Category;
use Illuminate\Http\Request;
use Illuminate\Support\Str;

class CategoryController extends Controller
{
    public function index(Request $request)
    {
        $perPage = min(max((int) $request->query('per_page', 15), 1), 200);

        return Category::when($request->search, fn ($q, $s) => $q->where('name', 'like', "%{$s}%"))
            ->latest()->paginate($perPage);
    }

    public function store(Request $request)
    {
        $data = $request->validate(['name' => ['required', 'string'], 'description' => ['nullable', 'string'], 'is_active' => ['boolean']]);
        $data['slug'] = $this->uniqueSlug($data['name']);

        return Category::create($data);
    }

    public function show(Category $category)
    {
        return $category;
    }

    public function update(Request $request, Category $category)
    {
        $data = $request->validate(['name' => ['sometimes', 'string'], 'description' => ['nullable', 'string'], 'is_active' => ['boolean']]);
        if (isset($data['name'])) {
            $data['slug'] = $this->uniqueSlug($data['name'], $category->id);
        }
        $category->update($data);

        return $category;
    }

    /**
     * The slug column is globally unique, so tenants creating the same
     * category name get a stable suffix instead of a database error.
     */
    private function uniqueSlug(string $name, ?int $ignoreId = null): string
    {
        $base = Str::slug($name) ?: 'kategori';
        $slug = $base;
        $suffix = 2;

        while (Category::withoutTenantScope()
            ->where('slug', $slug)
            ->when($ignoreId, fn ($query) => $query->where('id', '!=', $ignoreId))
            ->exists()) {
            $slug = $base.'-'.$suffix++;
        }

        return $slug;
    }

    public function destroy(Category $category)
    {
        $category->delete();

        return response()->json(['message' => 'deleted']);
    }
}
