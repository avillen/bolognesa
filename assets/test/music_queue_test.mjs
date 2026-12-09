import test from "node:test";
import assert from "node:assert/strict";
import { createMusicQueue } from "../js/music/player/model/queue.mjs";

test("an album queue navigates in order and stops at its boundaries", () => {
  const queue = createMusicQueue();
  queue.replace([{ id: 1 }, { id: 2 }]);
  assert.equal(queue.nextIndex(), 0);
  queue.select(0);
  assert.equal(queue.current().id, 1);
  assert.equal(queue.nextIndex(), 1);
  queue.select(1);
  assert.equal(queue.nextIndex(), null);
  queue.clear();
  assert.deepEqual(queue.snapshot(), { tracks: [], index: -1, revision: 4 });
});

test("queue snapshots do not expose mutable track data", () => {
  const tracks = [{ id: 1 }];
  const queue = createMusicQueue();
  queue.replace(tracks);
  tracks[0].id = 2;
  const snapshot = queue.snapshot();
  snapshot.tracks[0].id = 3;
  assert.equal(queue.snapshot().tracks[0].id, 1);
});

test("the queue revision changes only when the queue changes", () => {
  const queue = createMusicQueue();
  queue.replace([{ id: 1 }]);
  const revision = queue.snapshot().revision;
  assert.equal(queue.clearUpcoming(), true);
  assert.equal(queue.snapshot().revision, revision + 1);
  assert.equal(queue.clearUpcoming(), false);
  queue.select(5);
  assert.equal(queue.snapshot().revision, revision + 1);
});

test("only entries after the current one can be jumped to", () => {
  const queue = createMusicQueue();
  queue.replace([{ id: 1 }, { id: 2 }, { id: 3 }]);
  queue.select(1);
  const [first, second, third] = queue.snapshot().tracks.map((track) => track.entry_id);
  assert.equal(queue.upcomingIndexOf(third), 2);
  assert.equal(queue.upcomingIndexOf(second), -1);
  assert.equal(queue.upcomingIndexOf(first), -1);
  assert.equal(queue.upcomingIndexOf(999), -1);
});
