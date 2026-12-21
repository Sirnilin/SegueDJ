part of 'player_handler.dart';

/// The queue: what plays, in what order, and where the endless ones refill from.
extension HandlerQueue on SegueAudioHandler {
  void _publishQueue() {
    final end = math.min(_tracks.length, math.max(0, _index) + 201);
    _publishedEnd = end;
    queue.add([for (final t in _tracks.take(end)) _toMediaItem(t)]);
  }

  /// Near the end of what the system was given: give it more.
  void _extendQueue() {
    if (_publishedEnd < _tracks.length && _index + 50 > _publishedEnd) {
      _publishQueue();
    }
  }

  void _queueChanged() {
    _checkGapless();
    _publishQueue();
    queueVersion.value++;
    _changed();
  }

  /// A tap on a song in a list: the song that's playing pauses or goes on
  /// (like Yandex Music), any other starts from the beginning.
  Future<void> tapTrack(List<Track> list, int index, {String? context}) {
    final t = list[index];
    if (current?.key == t.key) {
      if (context != null) playContext.value = context;
      return isPlaying ? pause() : play();
    }
    return playList(list, index, context: context);
  }

  /// Replaces the queue with [list] and starts playing [list[start]].
  Future<void> playList(
    List<Track> list,
    int start, {
    Duration? startAt,
    String? context,
  }) async {
    playContext.value = context;
    if (_out != null) {
      // Remote: it plays there.
      final from = start > 50 ? start - 50 : 0;
      await _out!.send('restore', {
        'snapshot': {
          'queue': [for (final t in list.skip(from).take(200)) t.toJson()],
          'index': start - from,
          'positionMs': startAt?.inMilliseconds ?? 0,
          'playing': true,
        },
      });
      return;
    }
    _refill = null;
    waveTitle.value = null;
    _tracks
      ..clear()
      ..addAll(list);
    _queueChanged();
    await _playIndex(start, startAt: startAt);
  }

  /// Plays [first] and keeps going with whatever [more] returns, forever.
  Future<void> playEndless(
    List<Track> first,
    Future<List<Track>> Function() more, {
    required String title,
  }) async {
    final now = current;
    if (_out == null && now != null && first.first.key == now.key) {
      // The wave starts from the song that's playing: it goes on where it
      // is, only what comes after changes.
      playContext.value = null;
      _tracks
        ..clear()
        ..add(now)
        ..addAll(first.skip(1));
      _index = 0;
      _queueChanged();
      if (!isPlaying) await play();
    } else {
      await playList(first, 0);
    }
    _refill = more;
    waveTitle.value = title;
  }

  /// A queue restored from where it stopped goes on as [title]'s wave.
  void continueEndless(Future<List<Track>> Function() more, String title) {
    _refill = more;
    waveTitle.value = title;
  }

  /// Corrected song data (e.g. an artist name fixed in the library):
  /// updates the queue and what's shown as playing.
  void updateTracks(Map<String, Track> byKey) {
    var changed = false;
    for (var i = 0; i < _tracks.length; i++) {
      final fixed = byKey[_tracks[i].key];
      if (fixed != null) {
        _tracks[i] = fixed;
        changed = true;
      }
    }
    if (!changed) return;
    _queueChanged();
    final t = current;
    if (t != null && byKey.containsKey(t.key)) {
      final item = mediaItem.value;
      mediaItem.add(
        _toMediaItem(t).copyWith(duration: item?.duration ?? t.duration),
      );
    }
  }

  /// Takes upcoming songs matching [test] out of the queue (the wave
  /// dropping an artist you just skipped twice).
  /// [keep]: the first that many upcoming songs stay whatever they are
  /// (the next one is usually loaded already).
  void removeUpcomingWhere(bool Function(Track t) test, {int keep = 0}) {
    if (_out != null) return;
    final before = _tracks.length;
    final cut = math.min(_tracks.length, _index + 1 + keep);
    final head = _tracks.sublist(0, cut);
    final rest = _tracks.sublist(cut)..removeWhere(test);
    if (head.length + rest.length == before) return;
    _tracks
      ..clear()
      ..addAll(head)
      ..addAll(rest);
    _queueChanged();
    _prefetchNext();
    unawaited(_maybeRefill());
  }

  /// Moves a queue item (drag & drop in the queue view). [to] is the final
  /// index, as ReorderableListView.onReorderItem reports it.
  void moveQueueItem(int from, int to) {
    if (from == to || from < 0 || from >= _tracks.length) return;
    final t = _tracks.removeAt(from);
    final dest = to.clamp(0, _tracks.length);
    _tracks.insert(dest, t);
    // Keep pointing at the track that is playing.
    if (from == _index) {
      _index = dest;
    } else if (from < _index && dest >= _index) {
      _index--;
    } else if (from > _index && dest <= _index) {
      _index++;
    }
    _queueChanged();
    _prefetchNext();
  }

  Future<void> _maybeRefill() async {
    final refill = _refill;
    if (refill == null || _refilling || _index < _tracks.length - 3) return;
    _refilling = true;
    try {
      final have = {for (final t in _tracks) t.key};
      final more = (await refill()).where((t) => have.add(t.key)).toList();
      if (more.isNotEmpty && identical(refill, _refill)) {
        _tracks.addAll(more);
        _queueChanged();
        _prefetchNext();
      }
    } catch (e) {
      debugPrint('wave refill: $e');
    } finally {
      _refilling = false;
    }
  }
}
