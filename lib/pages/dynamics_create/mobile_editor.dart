part of 'view.dart';

extension _MobileEditor on _CreateDynPanelState {
  Widget _mobileEditor() {
    final l10n = context.l10n;
    return Obx(() {
      final topic = _topic.value;
      final busy = _busy.value;
      return MobileComposer(
        title: _isEdit ? l10n.feedEditPostTitle : l10n.feedCreatePostTitle,
        close: _draft.close,
        openDrafts: _draft.openList,
        busy: busy,
        accessory: _buildPrivateWidget(),
        action: _publishTime.value == null
            ? l10n.feedPublish
            : l10n.feedScheduledPost,
        publish: enablePublish.value || imageList.isNotEmpty
            ? onPublishThrottle
            : null,
        editor: [
          if (_showTitle.value)
            TextField(
              key: const ValueKey('composeTitle'),
              focusNode: _titleFocus,
              controller: _titleEditCtr,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => focusNode.requestFocus(),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              decoration: composeDecoration(
                context,
                l10n.feedOptionalTitleHint,
              ),
              inputFormatters: [LengthLimitingTextInputFormatter(20)],
            ),
          RichTextField(
            key: key,
            controller: editController,
            focusNode: focusNode,
            textInputAction: TextInputAction.newline,
            minLines: 5,
            maxLines: null,
            onChanged: onChanged,
            decoration: composeDecoration(context, l10n.feedShareThoughts),
            style: theme.textTheme.bodyLarge?.copyWith(
              fontSize: 17,
              height: 1.55,
            ),
            contextMenuBuilder: (context, state) =>
                AdaptiveTextSelectionToolbar.buttonItems(
                  anchors: state.contextMenuAnchors,
                  buttonItems: [
                    ...state.contextMenuButtonItems,
                    ContextMenuButtonItem(
                      label: l10n.feedPastePicture,
                      onPressed: () {
                        state.hideToolbar();
                        _pastePicture();
                      },
                    ),
                  ],
                ),
          ),
          if (topic != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: InputChip(
                avatar: const Icon(CustomIcons.topic_tag, size: 18),
                label: Text(topic.second, overflow: TextOverflow.ellipsis),
                onPressed: _onSelectTopic,
                onDeleted: () => _topic.value = null,
              ),
            ),
          if (_publishTime.value != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: _buildPubTimeWidget,
            ),
          if (_reserveCard.value != null) _buildReserveItem(),
          const SizedBox(height: 12),
          Obx(
            () => ComposeImageGrid(
              images: imageList.toList(),
              limit: limit,
              add: _pick,
              remove: (image) {
                imageList.remove(image);
                _uploads.remove(image);
                _progress.remove(image);
                if (image is FilePicModel) File(image.path).tryDel();
                onChanged(editController.text);
              },
              crop: (image) async {
                final index = imageList.indexOf(image);
                if (index < 0) return;
                await onCropImage(index, image);
                if (mounted && !imageList.contains(image)) {
                  _uploads.remove(image);
                  _progress.remove(image);
                }
              },
              onMove: (from, to) {
                final photos = imageList.toList();
                photos.insert(to, photos.removeAt(from));
                imageList.assignAll(photos);
              },
              progress: Map.of(_progress),
              retry: _retryUpload,
            ),
          ),
        ],
        tools: [
          ToolbarIconButton(
            icon: const Icon(Icons.add_photo_alternate_outlined, size: 23),
            tooltip: l10n.commonImage,
            selected: false,
            onPressed: imageList.length < limit ? _pick : null,
          ),
          emojiBtn,
          atBtn,
          ToolbarIconButton(
            icon: const Icon(CustomIcons.topic_tag, size: 22),
            tooltip: l10n.feedSelectTopic,
            selected: topic != null,
            onPressed: _onSelectTopic,
          ),
          if (!_isEdit) voteBtn,
          moreBtn,
        ],
        panel: buildPanelContainer(theme.colorScheme.surface),
      );
    });
  }

  void _pick() {
    hidePanel();
    onPickImageThrottle(() {
      if (mounted) onChanged(editController.text);
    });
  }

  Future<void> _pastePicture() async {
    if (imageList.length >= limit) {
      SmartDialog.showToast(context.l10n.replyMaxImages(limit));
      return;
    }
    try {
      const channel = MethodChannel(
        'io.github.sanshanhyo.expiliplus/compose_clipboard',
      );
      final path = await channel.invokeMethod<String>('pasteImage');
      if (path != null) {
        if (!mounted ||
            imageList.length >= limit ||
            isPublishing ||
            !_draft.checkOwner()) {
          File(path).tryDel();
          return;
        }
        imageList.add(FilePicModel(path: path));
        onChanged(editController.text);
        return;
      }
    } on PlatformException {
      // Permission may have been denied by the user.
    } on MissingPluginException {
      // Previously installed builds may not include the clipboard bridge.
    }
    if (mounted) SmartDialog.showToast(context.l10n.feedNoPicture);
  }

  Widget _mobileMore() {
    final l10n = context.l10n;
    final height = max(
      MediaQuery.isTabletOf(context) ? 260.0 : 176.0,
      controller.keyboardHeight,
    );
    return SizedBox(
      height: height,
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        children: [
          Obx(
            () => SwitchListTile(
              secondary: const Icon(Icons.title_rounded),
              title: Text(l10n.feedTitle),
              value: _showTitle.value,
              onChanged: (visible) async {
                if (!visible &&
                    _titleEditCtr.text.isNotEmpty &&
                    !await showConfirmDialog(
                      context: context,
                      actionType: ConfirmAction.clear,
                      title: Text(l10n.feedTitle),
                    )) {
                  return;
                }
                if (!mounted) return;
                _showTitle.value = visible;
                if (visible) {
                  hidePanel();
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _titleFocus.requestFocus();
                  });
                } else {
                  _titleEditCtr.clear();
                }
              },
            ),
          ),
          ListTile(
            leading: const Icon(Icons.content_paste_rounded),
            title: Text(l10n.feedPastePicture),
            onTap: () {
              hidePanel();
              _pastePicture();
            },
          ),
          ListTile(
            leading: const Icon(Icons.chat_bubble_outline_rounded),
            title: Text(l10n.feedCommentPermissions),
            trailing: Obx(_buildReplyOptionWidget),
          ),
          if (!_isEdit) ...[
            ListTile(
              leading: const Icon(CustomIcons.live_reserve),
              title: Text(l10n.feedLiveReservation),
              onTap: _onReserve,
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Obx(() => _buildPubTimeWidget),
            ),
          ],
        ],
      ),
    );
  }

  Future<Map<String, dynamic>?> _upload(PicModel image) async {
    if (image is OpusPicModel) return image.toJson();
    if (_uploads.containsKey(image)) return _uploads[image];
    if (image is! FilePicModel || !_draft.checkOwner()) return null;
    _progress[image] = 0;
    try {
      final result = await MsgHttp.uploadBfs(
        path: image.path,
        category: 'daily',
        biz: 'new_dyn',
        cancelToken: _cancelUpload,
        onSendProgress: (sent, total) {
          if (mounted && total > 0) {
            final n = (sent / total).clamp(0.0, .99);
            if (n - (_progress[image] ?? 0) >= .02) _progress[image] = n;
          }
        },
      );
      if (!mounted) return null;
      if (result case Success(:final response)) {
        _progress[image] = 1;
        return _uploads[image] = {
          'img_width': response.imageWidth,
          'img_height': response.imageHeight,
          'img_size': response.imgSize,
          'img_src': response.imageUrl,
        };
      }
      result.toast();
    } on Object {
      if (mounted) SmartDialog.showToast(context.l10n.feedUploadFailed);
    }
    if (mounted) _progress[image] = -1;
    return null;
  }

  Future<void> _retryUpload(PicModel image) async {
    if (isPublishing || !_draft.checkOwner()) return;
    isPublishing = true;
    _busy.value = true;
    try {
      await _upload(image);
    } finally {
      isPublishing = false;
      if (mounted) _busy.value = false;
    }
  }
}
