import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

class ShareIconButton extends StatelessWidget {
  const ShareIconButton({
    super.key,
    required this.requestLink,
    this.isLoading = false,
  });

  final Future<Uri?> Function()? requestLink;
  final bool isLoading;

  Future<void> _showOptions(BuildContext context) async {
    final link = await requestLink?.call();
    if (link == null || !context.mounted) return;

    await showPetShareOptions(context, link);
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'share_profile'.tr,
      icon: isLoading
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.share),
      onPressed:
          isLoading || requestLink == null ? null : () => _showOptions(context),
    );
  }
}

Future<void> showPetShareOptions(BuildContext context, Uri link) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _ShareOptions(link: link),
    );

class _ShareOptions extends StatelessWidget {
  const _ShareOptions({required this.link});

  final Uri link;

  Future<void> _copy(BuildContext context) async {
    try {
      await Clipboard.setData(ClipboardData(text: link.toString()));
      if (!context.mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text('share_link_copied'.tr)));
    } on PlatformException {
      if (context.mounted) _showError(context);
    }
  }

  Future<void> _share(BuildContext context) async {
    final box = context.findRenderObject();
    final origin = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    try {
      await SharePlus.instance.share(
        ShareParams(
          uri: link,
          sharePositionOrigin: origin,
          mailToFallbackEnabled: false,
        ),
      );
    } catch (_) {
      if (context.mounted) _showError(context);
    }
  }

  Future<void> _open(BuildContext context) async {
    try {
      if (await launchUrl(link, mode: LaunchMode.externalApplication)) return;
    } on PlatformException {
      // The link is still available to copy.
    }
    if (context.mounted) _showError(context, 'open_share_link_failed');
  }

  void _showError(BuildContext context, [String key = 'share_action_failed']) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(key.tr)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('share_profile'.tr,
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            SelectableText(link.toString()),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.open_in_browser),
              title: Text('open_share_link'.tr),
              onTap: () => _open(context),
            ),
            ListTile(
              leading: const Icon(Icons.copy),
              title: Text('copy_share_link'.tr),
              onTap: () => _copy(context),
            ),
            Builder(
              builder: (context) => ListTile(
                leading: const Icon(Icons.send),
                title: Text('share_with_apps'.tr),
                onTap: () => _share(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
