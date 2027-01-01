<?php

declare(strict_types=1);

namespace OCA\PriNotes\Service;

/** Which tags a note may carry: only those of the note's owner. */
final class TagOwnership {
    /**
     * @param array $requested tag ids as a client sent them
     * @param int[] $owned ids of the user's own tags
     * @return int[] the requested ids that belong to the user, each once
     */
    public static function onlyOwned(array $requested, array $owned): array {
        $ids = [];
        foreach ($requested as $id) {
            if (is_numeric($id) && in_array((int)$id, $owned, true)) {
                $ids[(int)$id] = (int)$id;
            }
        }
        return array_values($ids);
    }
}
