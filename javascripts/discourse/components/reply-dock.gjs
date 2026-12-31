import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { modifier } from "ember-modifier";
import { themePrefix } from "virtual:theme";
import DockedComposer from "discourse/components/docked-composer";
import TrackedMediaQuery from "discourse/lib/tracked-media-query";
import { getUploadMarkdown } from "discourse/lib/uploads";
import Composer from "discourse/models/composer";
import Draft from "discourse/models/draft";
import dAvatar from "discourse/ui-kit/helpers/d-avatar";
import { i18n } from "discourse-i18n";

// Keep pointer tracking local to the dock, outside Ember's render cycle.
const followPointer = modifier((element) => {
  const motion = window.matchMedia(
    "(hover: hover) and (pointer: fine) and (prefers-reduced-motion: no-preference)"
  );
  let frame;
  function move(event) {
    if (!motion.matches || event.pointerType === "touch") {
      return;
    }
    cancelAnimationFrame(frame);
    frame = requestAnimationFrame(() => {
      const { left, width } = element.getBoundingClientRect();
      const fraction = Math.max(0, Math.min(1, (event.clientX - left) / width));
      element.style.setProperty("--vn-glow-x", `${fraction * 100}%`);
    });
  }
  function reset() {
    cancelAnimationFrame(frame);
    element.style.removeProperty("--vn-glow-x");
  }
  element.addEventListener("pointermove", move);
  element.addEventListener("pointerleave", reset);
  motion.addEventListener("change", reset);
  return () => {
    reset();
    element.removeEventListener("pointermove", move);
    element.removeEventListener("pointerleave", reset);
    motion.removeEventListener("change", reset);
  };
});

export default class ReplyDock extends Component {
  @service currentUser;
  @service composer;
  @service dialog;
  @service site;

  @tracked sending = false;

  wide = new TrackedMediaQuery("(min-width: 68rem)");

  willDestroy() {
    super.willDestroy(...arguments);
    this.wide.teardown();
  }

  get visible() {
    const topic = this.args.outletArgs.model;
    return (
      this.currentUser &&
      this.wide.matches &&
      !this.site.mobileView &&
      !this.site.isReadOnly &&
      !this.composer.visible &&
      topic.archetype === "regular" &&
      !topic.is_nested_view &&
      topic.details?.can_create_post
    );
  }

  // A topic transition can reuse this outlet. Remount the editor (including
  // upload state) and isolate browser drafts by author as well as topic.
  get editors() {
    const topic = this.args.outletArgs.model;
    return [{ topic, key: `varnish-reply-${this.currentUser.id}-${topic.id}` }];
  }

  // Hand off to the normal composer service for validation, plugin hooks,
  // slow mode, approval and errors. Never replace a draft the user has open.
  @action
  async send(topic, { raw, uploads, typingTime }) {
    if (this.sending || !this.visible || topic !== this.args.outletArgs.model) {
      return false;
    }
    this.sending = true;
    try {
      return await this.submitReply(topic, raw, uploads, typingTime);
    } finally {
      this.sending = false;
    }
  }

  async submitReply(topic, raw, uploads, typingTime) {
    // A regular reply or an edit may have been drafted in another tab.
    const saved = await Draft.get(topic.draft_key);
    if (
      this.isDestroying ||
      !this.visible ||
      topic !== this.args.outletArgs.model
    ) {
      return false;
    }
    if (saved.draft) {
      this.dialog.alert(i18n(themePrefix("varnish.draft_conflict")));
      return false;
    }
    const reply = [raw, ...uploads.map(getUploadMarkdown)]
      .filter(Boolean)
      .join("\n\n");
    await this.composer.open({
      action: Composer.REPLY,
      topic,
      draftKey: topic.draft_key,
      draftSequence: saved.draft_sequence,
      reply,
      typingTime,
      ignoreIfChanged: true,
    });
    const model = this.composer.model;
    if (
      model?.topic !== topic ||
      !model.viewOpen ||
      model.action !== Composer.REPLY ||
      model.reply !== reply
    ) {
      return false;
    }
    // Once accepted, the full composer owns the draft, including any
    // corrections required by validation. Don't duplicate it in the dock.
    await this.composer.save(false);
    return true;
  }

  <template>
    {{#if this.visible}}
      {{#each this.editors key="key" as |editor|}}
        <DockedComposer
          inert={{this.sending}}
          @autoResize={{true}}
          @categoryId={{editor.topic.category.id}}
          @class="vn-dock"
          @composerEvents={{false}}
          @draftKey={{editor.key}}
          @isSubmitting={{this.sending}}
          @maxResizeOffset={{200}}
          @onSubmit={{fn this.send editor.topic}}
          @placeholder={{i18n (themePrefix "varnish.reply")}}
          @submitOnEnter={{false}}
          @submitTitle="topic.reply.title"
          @topicId={{editor.topic.id}}
          {{followPointer}}
        >
          <:header>{{dAvatar this.currentUser imageSize="medium"}}</:header>
        </DockedComposer>
      {{/each}}
    {{/if}}
  </template>
}
