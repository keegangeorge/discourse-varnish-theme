import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { getOwner } from "@ember/owner";
import { service } from "@ember/service";
import BulkSelectHelper from "discourse/lib/bulk-select-helper";
import getURL, { withoutPrefix } from "discourse/lib/get-url";
import {
  canDismissNewAndStopTracking,
  dismissNewLabel,
  dismissNewOptions,
  dismissReadLabel,
  newListSubset,
  showDismissReadModal,
} from "discourse/lib/topic-dismiss";
import DButton from "discourse/ui-kit/d-button";
import DComboButton from "discourse/ui-kit/d-combo-button";
import DDropdownMenu from "discourse/ui-kit/d-dropdown-menu";
import { i18n } from "discourse-i18n";

function feedUrl(path) {
  const url = new URL(path, window.location.origin);
  url.searchParams.sort();
  return url.href;
}

export default class NewFeedDismiss extends Component {
  @service currentUser;
  @service modal;
  @service router;

  @tracked busy = false;

  get subset() {
    return newListSubset(this.args.reader.browserList);
  }

  get label() {
    if (this.args.unread) {
      return dismissReadLabel(this.args.selected.length);
    }
    return dismissNewLabel({
      unifiedNew: this.currentUser.unified_new_enabled,
      subset: this.subset,
      selectedCount: this.args.selected?.length ?? 0,
    });
  }

  get hasMenu() {
    return (
      !this.args.unread &&
      this.currentUser.unified_new_enabled &&
      canDismissNewAndStopTracking(this.subset)
    );
  }

  @action
  async dismiss(untrack, close) {
    if (this.busy) {
      return;
    }
    const { reader } = this.args;
    const url = reader.topic
      ? reader.sourceUrl
      : getURL(this.router.currentURL);
    const subset = this.subset;
    const selected = this.args.selected?.slice() ?? [];
    const unread = this.args.unread;
    const owner = getOwner(this);
    this.busy = true;
    try {
      if (untrack) {
        await close();
      }
      // Core reads tracked filters from the current route and refreshes that
      // route after dismissal. Restore the original list before calling it.
      if (reader.topic) {
        await this.router.transitionTo(withoutPrefix(url)).followRedirects();
      }
      if (
        !reader.discovery.onDiscoveryRoute ||
        feedUrl(getURL(this.router.currentURL)) !== feedUrl(url)
      ) {
        return;
      }
      const controller = owner.lookup(
        `controller:${this.router.currentRouteName}`
      );
      if (
        controller?.model?.list !== reader.currentTopicList ||
        !(unread ? controller?.showDismissRead : controller?.showResetNew) ||
        controller.bulkSelectHelper.selected.length ||
        newListSubset(reader.currentTopicList) !== subset
      ) {
        return;
      }
      if (unread) {
        // Snapshot the checked rows before opening the native confirmation.
        // Never let an empty selection fall through to a feed-wide dismissal.
        if (selected.length) {
          const helper = new BulkSelectHelper(this, selected);
          showDismissReadModal(this.modal, {
            selectedCount: selected.length,
            dismissRead: (stopTracking) => {
              if (feedUrl(getURL(reader.router.currentURL)) === feedUrl(url)) {
                helper.dismissRead(stopTracking ? "topics" : "posts");
              }
            },
          });
        }
        return;
      }
      controller.bulkSelectHelper.setTopics(selected);
      try {
        await controller.resetNew({ ...dismissNewOptions(subset), untrack });
      } finally {
        controller.bulkSelectHelper.clear();
      }
    } finally {
      this.busy = false;
    }
  }

  <template>
    <div class="vn-dismiss">
      <DComboButton
        @btnTypeClass="btn-default"
        @hasMenu={{this.hasMenu}}
        as |combo|
      >
        <combo.Button
          @action={{fn this.dismiss false}}
          @disabled={{this.busy}}
          @icon="check"
          @translatedLabel={{this.label}}
        />
        <combo.Menu
          aria-label={{i18n "topics.bulk.dismiss_new_menu"}}
          @identifier="vn-dismiss-menu"
          @placement="top-end"
          as |menu|
        >
          <DDropdownMenu as |dropdown|>
            <dropdown.item>
              <DButton
                class="dismiss-new-stop-tracking"
                @action={{fn this.dismiss true menu.close}}
                @label="topics.bulk.dismiss_and_stop_tracking"
              />
            </dropdown.item>
          </DDropdownMenu>
        </combo.Menu>
      </DComboButton>
    </div>
  </template>
}
