<?php

declare(strict_types=1);

require_once __DIR__ . '/../lib/Service/TagOwnership.php';

use OCA\PriNotes\Service\TagOwnership;

$failures = 0;
function check(string $name, mixed $actual, mixed $expected): void {
    global $failures;
    if ($actual !== $expected) {
        $failures++;
        echo "FAIL $name: expected " . var_export($expected, true) . ', got ' . var_export($actual, true) . "\n";
    }
}

// A note may only carry tags of its owner.
check('own tags kept', TagOwnership::onlyOwned([1, 2], [1, 2, 3]), [1, 2]);
check('another user\'s tag dropped', TagOwnership::onlyOwned([1, 99], [1, 2]), [1]);
check('only foreign', TagOwnership::onlyOwned([99], [1]), []);
check('user without tags', TagOwnership::onlyOwned([1], []), []);
check('ids sent as text', TagOwnership::onlyOwned(['2', '99'], [2]), [2]);
check('duplicates once', TagOwnership::onlyOwned([2, 2], [2]), [2]);
check('rubbish ignored', TagOwnership::onlyOwned(['x', null, [], -1, 0], [1]), []);
check('empty clears the tags', TagOwnership::onlyOwned([], [1]), []);

echo $failures === 0 ? "OK\n" : "$failures FAILED\n";
exit($failures === 0 ? 0 : 1);
