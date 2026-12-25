part of 'studio_screen.dart';

TextStyle _font(
  double s, {
  Color color = _light,
  FontWeight weight = FontWeight.w600,
}) => TextStyle(
  fontFamily: 'StudioManrope',
  fontSize: s,
  color: color,
  fontWeight: weight,
  letterSpacing: s > 18 ? -.55 : 0,
);
Widget _lineText(String s, {double size = 14, Color color = _light}) => Text(
  s,
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
  style: _font(size, color: color),
);
Widget _box(Widget child, {bool tinted = false}) => DecoratedBox(
  decoration: BoxDecoration(
    color: _panel,
    borderRadius: BorderRadius.circular(22),
    border: Border.all(color: _line),
    gradient: tinted
        ? const LinearGradient(
            colors: [Color(0xFF26233C), Color(0xFF1B1C27)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          )
        : null,
  ),
  child: Material(type: MaterialType.transparency, child: child),
);

extension _View on _StudioState {
  Widget _bar() => SizedBox(
    height: 76,
    child: Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: _lime,
          ),
          child: const Icon(Icons.graphic_eq_rounded, size: 27, color: _ink),
        ),
        const SizedBox(width: 11),
        Text('Segue DJ', style: _font(23, weight: FontWeight.w800)),
        if (MediaQuery.sizeOf(context).width > 630) ...[
          const SizedBox(width: 18),
          Text('Локальный сет', style: _font(14, color: _muted)),
        ],
        const Spacer(),
        if (MediaQuery.sizeOf(context).width < 500)
          IconButton(
            onPressed: busy ? null : leave,
            icon: const Icon(Icons.library_music_outlined),
            tooltip: widget.openLibrary == null ? 'Назад' : 'Библиотека',
          )
        else
          TextButton.icon(
            onPressed: busy ? null : leave,
            style: TextButton.styleFrom(foregroundColor: _light),
            icon: const Icon(Icons.library_music_outlined, size: 19),
            label: Text(widget.openLibrary == null ? 'Назад' : 'Библиотека'),
          ),
      ],
    ),
  );

  Widget _monitor() {
    final s = result;
    final idx = s == null ? 0 : s.cues.where((v) => v.end <= pos).length;
    final active = s != null && idx < s.cues.length && pos >= s.cues[idx].start
        ? s.cues[idx]
        : null;
    final title = s == null
        ? (paths.isEmpty ? 'Твой первый сет' : fileTitle(paths.first))
        : active == null
        ? s.tracks[idx].title
        : '${active.source.title}   →   ${active.target.title}';
    final label = job != null
        ? status
        : s == null
        ? (paths.isEmpty
              ? 'Добавь два трека или больше, чтобы услышать переходы'
              : '${paths.length} в очереди · ${style.hint}')
        : changed
        ? 'Настройки изменились · пересобери сет'
        : active != null
        ? '${active.link.effect.title}    /    ${active.link.reason}'
        : '${s.tracks[idx].tempo}    /    ${s.tracks[idx].tone}    /    ${idx + 1} из ${s.tracks.length}';
    final small = MediaQuery.sizeOf(context).width < 540;
    return _box(
      Padding(
        padding: EdgeInsets.fromLTRB(small ? 14 : 22, 19, small ? 14 : 22, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _lineText(title, size: small ? 20 : 25),
            const SizedBox(height: 4),
            _lineText(label, size: 13, color: active != null ? _lime : _muted),
            const SizedBox(height: 14),
            SizedBox(
              height: 76,
              child: LayoutBuilder(
                builder: (_, dim) {
                  void seek(double x) {
                    if (s != null) jump(x / dim.maxWidth * s.seconds);
                  }

                  return MouseRegion(
                    cursor: s == null
                        ? SystemMouseCursors.basic
                        : SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) => seek(d.localPosition.dx),
                      onHorizontalDragUpdate: (d) => seek(d.localPosition.dx),
                      child: CustomPaint(
                        painter: _Wave(s, pos, progress, job != null),
                        size: dim.biggest,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 3),
            Row(
              children: [
                _lineText(_time(pos), size: 12, color: _muted),
                const Spacer(),
                _lineText(_time(s?.seconds ?? 0), size: 12, color: _muted),
              ],
            ),
            Row(
              children: [
                if (!small)
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        onPressed: s == null || busy ? null : save,
                        tooltip: 'Сохранить WAV',
                        icon: const Icon(Icons.save_alt_rounded),
                      ),
                    ),
                  ),
                if (small) const Spacer(),
                IconButton(
                  onPressed: s == null || busy ? null : () => next(-1),
                  tooltip: 'Предыдущий переход  ←',
                  icon: const Icon(Icons.skip_previous_rounded, size: 30),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: busy
                      ? null
                      : s == null
                      ? paths.length > 1
                            ? start
                            : null
                      : toggle,
                  style: IconButton.styleFrom(
                    backgroundColor: _lime,
                    foregroundColor: _ink,
                    disabledBackgroundColor: _line,
                  ),
                  icon: Icon(
                    playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    size: 33,
                  ),
                  tooltip: s == null
                      ? 'Собрать и слушать'
                      : 'Пуск / пауза · пробел',
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: s == null || busy ? null : () => next(1),
                  tooltip: 'Следующий переход  →',
                  icon: const Icon(Icons.skip_next_rounded, size: 30),
                ),
                if (!small)
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        const Icon(
                          Icons.volume_up_rounded,
                          size: 19,
                          color: _muted,
                        ),
                        Flexible(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 114),
                            child: Slider(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              value: volume,
                              onChanged: changeVolume,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  const Spacer(),
                  IconButton(
                    onPressed: s == null || busy ? null : save,
                    tooltip: 'Сохранить WAV',
                    icon: const Icon(Icons.save_alt_rounded),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
      tinted: true,
    );
  }

  Widget _queue() {
    final done = !changed && result != null;
    final rows = done ? result!.tracks.map((t) => t.path).toList() : paths;
    final small = MediaQuery.sizeOf(context).width < 550;
    return _box(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(19, 10, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: _lineText(
                    'Очередь${paths.isEmpty ? '' : '  ·  ${paths.length}'}',
                    size: 18,
                  ),
                ),
                if (!small)
                  TextButton.icon(
                    onPressed: busy ? null : () => add(),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Файлы'),
                  )
                else
                  IconButton(
                    onPressed: busy ? null : () => add(),
                    icon: const Icon(Icons.add),
                    tooltip: 'Файлы',
                  ),
                IconButton(
                  onPressed: busy ? null : () => add(folder: true),
                  tooltip: 'Добавить папку',
                  icon: const Icon(Icons.create_new_folder_outlined, size: 21),
                ),
                if (paths.isNotEmpty)
                  IconButton(
                    onPressed: busy ? null : () => modify(paths.clear),
                    tooltip: 'Очистить очередь',
                    icon: const Icon(Icons.playlist_remove_rounded),
                  ),
              ],
            ),
          ),
          const Divider(color: _line, height: 1),
          Expanded(
            child: paths.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.audio_file_outlined,
                            color: _violet,
                            size: 33,
                          ),
                          const SizedBox(height: 12),
                          Text('Музыка с компьютера', style: _font(17)),
                          const SizedBox(height: 4),
                          Text(
                            'MP3, FLAC, WAV, M4A, OGG и другие',
                            style: _font(13, color: _muted),
                          ),
                          const SizedBox(height: 15),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 9,
                            children: [
                              FilledButton.tonalIcon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: _line,
                                  foregroundColor: _light,
                                ),
                                onPressed: busy ? null : () => add(),
                                icon: const Icon(Icons.add_rounded),
                                label: const Text('Выбрать файлы'),
                              ),
                              TextButton(
                                onPressed: busy
                                    ? null
                                    : () => add(folder: true),
                                child: const Text('Вся папка'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: scroll,
                    itemCount: rows.length,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    itemBuilder: (context, i) {
                      final t = done ? result!.tracks[i] : null;
                      final cue = done && i > 0 ? result!.cues[i - 1] : null;
                      final active =
                          done &&
                          result!.cues.where((v) => v.start <= pos).length == i;
                      final name = fileTitle(rows[i]);
                      final sub = t == null
                          ? (i == 0 ? 'Стартовый трек' : rows[i])
                          : '${t.tempo}  ·  ${t.tone}  ·  ${cue?.link.effect.title ?? "Старт"}';
                      return ListTile(
                        contentPadding: const EdgeInsets.only(
                          left: 17,
                          right: 6,
                        ),
                        leading: SizedBox(
                          width: rows.length < 1000 ? 30 : 42,
                          child: Center(
                            child: active
                                ? const Icon(
                                    Icons.graphic_eq_rounded,
                                    color: _lime,
                                  )
                                : _lineText(
                                    (i + 1).toString().padLeft(2, '0'),
                                    size: 13,
                                    color: _muted,
                                  ),
                          ),
                        ),
                        minLeadingWidth: 26,
                        horizontalTitleGap: 12,
                        title: _lineText(name, color: active ? _lime : _light),
                        subtitle: Tooltip(
                          message: cue?.link.reason ?? rows[i],
                          child: _lineText(sub, size: 12, color: _muted),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (done && !small)
                              _lineText(
                                _time(cue?.start ?? 0),
                                size: 12,
                                color: _violet,
                              ),
                            if (cue != null && !small)
                              for (final score in [1, -1])
                                IconButton(
                                  tooltip: score > 0
                                      ? 'Чаще ставить эти два трека рядом'
                                      : 'Реже ставить эти два трека рядом',
                                  onPressed: busy
                                      ? null
                                      : () => vote(cue, score),
                                  color:
                                      votes[pairKey(
                                            cue.source.path,
                                            cue.target.path,
                                          )] ==
                                          score
                                      ? _lime
                                      : _muted,
                                  icon: Icon(
                                    score > 0
                                        ? Icons.thumb_up_alt_outlined
                                        : Icons.thumb_down_alt_outlined,
                                    size: 16,
                                  ),
                                ),
                            if (!done && i > 0 && !small)
                              IconButton(
                                tooltip: 'Поставить первым',
                                icon: const Icon(
                                  Icons.vertical_align_top_rounded,
                                  size: 18,
                                ),
                                onPressed: busy
                                    ? null
                                    : () => modify(
                                        () =>
                                            paths.insert(0, paths.removeAt(i)),
                                      ),
                              ),
                            IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 17,
                                color: _muted,
                              ),
                              tooltip: 'Убрать из очереди',
                              onPressed: busy
                                  ? null
                                  : () => modify(() => paths.remove(rows[i])),
                            ),
                          ],
                        ),
                        onTap: busy
                            ? null
                            : done
                            ? () => jump(
                                cue == null ? 0 : cue.start - 2,
                                play: true,
                              )
                            : () => modify(
                                () => paths.insert(0, paths.removeAt(i)),
                              ),
                      );
                    },
                  ),
          ),
          if (paths.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 14),
              child: _lineText(
                done
                    ? 'Нажми на трек, чтобы послушать переход'
                    : 'Нажми на трек, чтобы поставить его первым',
                size: 12,
                color: _muted,
              ),
            ),
        ],
      ),
    );
  }

  Widget _controls() => _box(
    Padding(
      padding: const EdgeInsets.fromLTRB(19, 17, 19, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('Автодиджей', style: _font(20, weight: FontWeight.w800)),
              const Spacer(),
              const Icon(Icons.tune_rounded, color: _violet, size: 23),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final v in Style.values)
                FractionallySizedBox(
                  widthFactor: .48,
                  child: OutlinedButton(
                    onPressed: busy
                        ? null
                        : () => modify(() {
                            style = v;
                            prefer = null;
                          }),
                    style: OutlinedButton.styleFrom(
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      minimumSize: const Size(0, 43),
                      foregroundColor: style == v ? _ink : _light,
                      backgroundColor: style == v ? _violet : _ink,
                      side: BorderSide(color: style == v ? _violet : _line),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      v.label,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 9),
          _lineText(style.hint, size: 13, color: _muted),
          const SizedBox(height: 17),
          DropdownButtonFormField<Move?>(
            key: ValueKey(style),
            initialValue: prefer,
            isExpanded: true,
            dropdownColor: _panel,
            borderRadius: BorderRadius.circular(16),
            style: _font(14),
            hint: const Text('Автовыбор'),
            decoration: InputDecoration(
              labelText: 'Переход',
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            items: [
              const DropdownMenuItem(value: null, child: Text('Автовыбор')),
              for (final fx in Move.values.where((e) => e != Move.stereo))
                DropdownMenuItem(value: fx, child: Text(fx.title)),
            ],
            onChanged: busy ? null : (v) => modify(() => prefer = v),
          ),
          const SizedBox(height: 14),
          _slider(
            'Интенсивность',
            '${(intensity * 100).round()}%',
            intensity,
            100,
            (v) => intensity = v,
          ),
          _slider(
            'Длина перехода',
            'до $duration с',
            (duration - 4) / 16,
            8,
            (v) => duration = 4 + (16 * v).round(),
          ),
          const SizedBox(height: 2),
          _toggle(
            'Подобрать порядок',
            'Темп, тональность и энергия',
            sort,
            (v) => sort = v,
          ),
          _toggle(
            'Только переходы',
            'По 5 секунд до и после стыка',
            preview,
            (v) => preview = v,
          ),
          const SizedBox(height: 6),
          if (MediaQuery.sizeOf(context).width >= 930) const Spacer(),
          if (job != null) ...[
            LinearProgressIndicator(
              value: progress,
              minHeight: 4,
              color: _lime,
            ),
            const SizedBox(height: 10),
          ],
          Text(
            job != null
                ? '${(progress * 100).round()}% · $status'
                : style == Style.mash || prefer == Move.mash
                ? 'Стемы .vocals.wav и .instrumental.wav рядом с треком. Без них — стереомикс.'
                : preview
                ? 'Короткая версия для проверки стыков. При разном темпе переход будет мягче.'
                : 'Полный сет · около 20 МБ на минуту. Для длинного микса автоматически включится RF64.',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: _font(12, color: _muted),
          ),
          const SizedBox(height: 13),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 49),
              backgroundColor: job != null ? _line : _lime,
              foregroundColor: job != null ? _light : _ink,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
            onPressed: job != null
                ? () {
                    job!.cancelled = true;
                    say('Остановка после текущего этапа');
                  }
                : paths.length >= 2 && !leaving
                ? start
                : null,
            icon: Icon(
              job != null ? Icons.stop_rounded : Icons.play_arrow_rounded,
            ),
            label: Text(
              job != null
                  ? 'Остановить'
                  : preview
                  ? 'Послушать переходы'
                  : 'Собрать и слушать',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _toggle(String name, String hint, bool v, ValueChanged<bool> fn) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _lineText(name),
                  _lineText(hint, size: 12, color: _muted),
                ],
              ),
            ),
            Switch(
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              value: v,
              onChanged: busy ? null : (x) => modify(() => fn(x)),
            ),
          ],
        ),
      );
  Widget _slider(
    String name,
    String hint,
    double v,
    int div,
    ValueChanged<double> fn,
  ) => Column(
    children: [
      Row(
        children: [
          _lineText(name),
          const Spacer(),
          _lineText(hint, size: 13, color: _lime),
        ],
      ),
      SizedBox(
        height: 37,
        child: Slider(
          value: v,
          divisions: div,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          onChanged: busy ? null : (x) => modify(() => fn(x)),
        ),
      ),
    ],
  );
}

class _Wave extends CustomPainter {
  const _Wave(this.session, this.pos, this.progress, this.busy);
  final Session? session;
  final double pos, progress;
  final bool busy;
  @override
  void paint(Canvas canvas, Size size) {
    final s = session;
    final portion = busy
        ? progress
        : s == null
        ? 0
        : pos / s.seconds;
    final n = math.max(1, (size.width / 4).floor());
    final line = Paint()
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    if (s != null && !busy) {
      for (final cue in s.cues) {
        final area = Rect.fromLTRB(
          cue.start / s.seconds * size.width,
          0,
          cue.end / s.seconds * size.width,
          size.height,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(area, const Radius.circular(5)),
          Paint()..color = _violet.withValues(alpha: .115),
        );
      }
    }
    for (var i = 0; i < n; i++) {
      final t = i / n, x = (i + .5) * size.width / n;
      double y;
      if (s == null || busy) {
        y =
            .05 +
            (.55 + .45 * math.sin(1.7 * i).abs()) *
                (.85 * math.exp(-math.pow((t - .23) * 7, 2)) +
                    .60 * math.exp(-math.pow((t - .46) * 10, 2)) +
                    .77 * math.exp(-math.pow((t - .77) * 8, 2)));
      } else {
        final first = (t * s.peaks.length).floor();
        final end = math.min(
          s.peaks.length,
          ((i + 1) / n * s.peaks.length).ceil(),
        );
        var peak = 0.0;
        for (var j = first; j < end; j++) {
          peak = math.max(peak, s.peaks[j]);
        }
        y = .035 + .92 * math.sqrt(peak);
      }
      final h = y * size.height * .48;
      line.color = t < portion
          ? _lime
          : s == null
          ? Color.lerp(_violet, _lime, t)!.withValues(alpha: .77)
          : _violet.withValues(alpha: .64);
      canvas.drawLine(
        Offset(x, size.height / 2 - h),
        Offset(x, size.height / 2 + h),
        line,
      );
    }
    if (s != null && !busy) {
      final x = portion * size.width;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..color = _light
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_Wave old) =>
      old.session != session ||
      old.pos != pos ||
      old.progress != progress ||
      old.busy != busy;
}
