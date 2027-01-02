<!--
  `#/kit`: every part of the app's kit and every icon, in the theme and the mode picked at the top. A page for building
  the app: its headings are the parts' names.
-->
<script lang="ts">
  import Appearance from '#lib/Appearance.svelte';
  import SwitchChip from '#lib/manage/cheats/SwitchChip.svelte';
  import LockSwitch from '#lib/manage/new/LockSwitch.svelte';
  import YamlChip from '#lib/manage/new/YamlChip.svelte';
  import Icon from '#lib/icons/Icon.svelte';
  import { ICON_NAMES } from '#lib/icons/icons.ts';
  import {
    decodeUserRef,
    decodeUserRefs,
    emptyLog,
    hue,
    themes as sharedThemes,
    version,
    type UserRefJs,
  } from '#lib/shared.ts';
  import SlotTag from '#lib/spoiler/SlotTag.svelte';
  import AvatarPill from '#lib/ui/AvatarPill.svelte';
  import Button from '#lib/ui/Button.svelte';
  import Check from '#lib/ui/Check.svelte';
  import Choice from '#lib/ui/Choice.svelte';
  import Confirm from '#lib/ui/Confirm.svelte';
  import Dialog from '#lib/ui/Dialog.svelte';
  import DialogSection from '#lib/ui/DialogSection.svelte';
  import FilePicker from '#lib/ui/FilePicker.svelte';
  import FindingSteps from '#lib/ui/FindingSteps.svelte';
  import FoldRow from '#lib/ui/FoldRow.svelte';
  import IconButton from '#lib/ui/IconButton.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Logo from '#lib/ui/Logo.svelte';
  import LogView from '#lib/ui/LogView.svelte';
  import MarkedText from '#lib/ui/MarkedText.svelte';
  import NumberField from '#lib/ui/NumberField.svelte';
  import PageFrame from '#lib/ui/PageFrame.svelte';
  import PlayerPicker from '#lib/ui/PlayerPicker.svelte';
  import Panel from '#lib/ui/Panel.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import ProgressBar from '#lib/ui/ProgressBar.svelte';
  import Section from '#lib/ui/Section.svelte';
  import Segments from '#lib/ui/Segments.svelte';
  import Select from '#lib/ui/Select.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import Spinner from '#lib/ui/Spinner.svelte';
  import RangeSlider from '#lib/ui/RangeSlider.svelte';
  import StepSlider from '#lib/ui/StepSlider.svelte';
  import Tabs from '#lib/ui/Tabs.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import Tip from '#lib/ui/Tip.svelte';
  import UserChip from '#lib/ui/UserChip.svelte';

  const themes = sharedThemes();

  let dialogOpen = $state(false);
  let tab = $state('overview');
  let choice = $state('left');
  let fruit = $state('apple');
  let many = $state(3);
  let text = $state('');
  let search = $state('Archipelago');
  let checked = $state(true);
  let progress = $state(0.42);
  let segment = $state('ALL');
  let folded = $state(true);
  let finding = $state(0);
  /** A controlled check: the box shows what is "saved", a click asks (Confirm) first. */
  let saved = $state(false);
  let asking = $state(false);
  let answer = $state('');
  let switched = $state(false);
  /** The number field's text, the file picker and what it brought (made-up files only). */
  let number = $state('');
  let filePicker: FilePicker | undefined = $state();
  let pickedFiles = $state('');
  /** The new session's slider and lock switch. */
  let slider = $state(2);
  let part = $state.raw({ low: 20, high: 60 });
  let lock = $state('random');
  /** The player picker's made-up accounts (one only invited) and the ones picked. */
  const accounts: UserRefJs[] = Array.from(
    decodeUserRefs(
      JSON.stringify([
        { id: 'u-alice', name: 'Alice' },
        { id: 'u-bob', name: 'Bob' },
        { id: 'u-test', name: 'Testplayer' },
        { id: 'u-erin', email: 'erin@example.org' },
      ]),
    ) ?? [],
  );
  let picked = $state.raw<UserRefJs[]>([]);

  /** A made-up game server's log: the gateway's lines in the accent, 300 lines to show it windowed. */
  const log = emptyLog().withStream(
    JSON.stringify({
      lines: Array.from({ length: 300 }, (_, i) => ({
        n: i + 1,
        ts: 1_765_800_000_000 + i * 1000,
        text: i % 50 === 0 ? `[gateway] Check ${i / 50 + 1}` : `Line ${i + 1}: Alice found the Moon Pearl`,
      })),
      last: 300,
    }),
  );

  const fruits = ['apple', 'pear', 'plum'].map((value) => ({ value, label: value }));
  const numbers = Array.from({ length: 30 }, (_, i) => ({ value: i + 1, label: `Option ${i + 1}` }));
  const colours = [
    'progression',
    'useful',
    'trap',
    'ok',
    'warn',
    'key',
    'locked',
    'muted',
    'accent',
  ];
  const swatches = [
    'background',
    'panel',
    'panel-alt',
    'border',
    'text',
    'muted',
    'brand-start',
    'brand-end',
    'on-brand',
    'bar-background',
    'live-dot',
    'offline-dot',
  ];
</script>

<PageFrame>
  <Appearance {themes} />

  <div class="card top">
    <Logo size={34} />
    <div class="grow">
      <h1 class="name heading">Randogeddon</h1>
      <p class="muted small">Kit · {version}</p>
    </div>
    <Logo size={20} />
  </div>

  <Section title="Colours" subtitle="themes.css">
    <div class="card pad wrap">
      {#each swatches as name (name)}
        <div class="swatch">
          <span class="chip" style:background-color="var(--c-{name})"></span>
          <code>--c-{name}</code>
        </div>
      {/each}
      <div class="swatch">
        <span class="chip gradient"></span>
        <code>--g-brand</code>
      </div>
    </div>
  </Section>

  <Section title="Buttons">
    {#snippet actions()}
      <SmallButton onclick={() => {}}>SmallButton</SmallButton>
    {/snippet}
    <div class="card pad wrap">
      <Button onclick={() => {}}>Button</Button>
      <Button danger onclick={() => {}}>Button danger</Button>
      <Button enabled={false}>Button disabled</Button>
      <SmallButton onclick={() => {}}>SmallButton</SmallButton>
      <IconButton icon="COPY" label="IconButton" onclick={() => {}} />
      <IconButton icon="CLOSE" label="IconButton disabled" disabled onclick={() => {}} />
      <IconButton icon="SEARCH" label="IconButton 28" size={28} onclick={() => {}} />
    </div>
  </Section>

  <Section title="Tabs">
    <div class="card pad column">
      <Tabs
        label="Tabs"
        options={[
          { value: 'overview', label: 'Overview' },
          { value: 'people', label: 'People' },
          { value: 'logic', label: 'Logic' },
        ]}
        selected={tab}
        onselect={(value) => (tab = value)}
        attention="logic"
      />
      <Tabs
        label="Tabs large, with a count"
        large
        options={[
          { value: 'overview', label: 'Overview' },
          { value: 'people', label: 'People', count: 3 },
        ]}
        selected={tab === 'people' ? 'people' : 'overview'}
        onselect={(value) => (tab = value)}
      />
      <Choice
        label="Choice"
        options={[
          { value: 'left', label: 'Left', icon: 'BACK' },
          { value: 'right', label: 'Right' },
          { value: 'below', label: 'Below', icon: 'CHEVRON' },
        ]}
        selected={choice}
        onselect={(value) => (choice = value)}
      />
      <div class="wrap">
        <Segments
          label="Segments"
          options={[
            { value: 'ALL', label: 'All' },
            { value: 'OPEN', label: 'Open' },
            { value: 'AVAILABLE', label: 'Available now' },
          ]}
          selected={segment}
          onselect={(value) => (segment = value)}
        />
        <Segments
          label="Small segments"
          small
          options={[
            { value: 'ALL', label: 'All' },
            { value: 'OPEN', label: 'Open' },
            { value: 'AVAILABLE', label: 'Available now' },
          ]}
          selected={segment}
          onselect={(value) => (segment = value)}
        />
      </div>
      <div>
        <FoldRow open={!folded} ontoggle={() => (folded = !folded)}>
          <span class="muted small">FoldRow: what follows it, folded</span>
        </FoldRow>
        {#if !folded}<p class="muted small">Unfolded.</p>{/if}
      </div>
    </div>
  </Section>

  <Section title="Inputs">
    <div class="card pad column">
      <div class="wrap">
        <SwitchChip text="available" on={switched} onchange={(on) => (switched = on)} testid="kit-switch-chip" />
        <SwitchChip text="available" on={false} enabled={false} onchange={() => {}} />
        <Select label="Select" options={fruits} selected={fruit} onselect={(value) => (fruit = value)} />
        <Select
          label="Select with search"
          options={numbers}
          selected={many}
          onselect={(value) => (many = value)}
          minHeight={34}
        />
      </div>
      <div class="fields">
        <TextField bind:value={text} placeholder="TextField" label="TextField" />
        <TextField bind:value={search} placeholder="Search" label="Search" clearable />
        <TextField value="" placeholder="34 px" label="34 px" minHeight={34} />
      </div>
      <div class="wrap">
        <NumberField
          value={number}
          placeholder="∞"
          min={1}
          max={100}
          label="NumberField"
          onchange={(value) => (number = value)}
          testid="kit-number"
        />
        <AvatarPill initial="B" hue={hue('Bob')} label="Bob" onclick={() => (answer = 'Bob')} testid="kit-avatar-pill">
          <span class="small">Bob</span>
        </AvatarPill>
        <SmallButton onclick={() => filePicker?.pick()}>Pick a file</SmallButton>
        <FilePicker
          bind:this={filePicker}
          kind="kit"
          accept=".txt"
          maxBytes={1024}
          onpicked={(files) => (pickedFiles = files.map((file) => file.fileName).join(', '))}
          testid="kit-file"
        />
        {#if pickedFiles}<span data-testid="kit-files">{pickedFiles}</span>{/if}
      </div>
      <div class="wrap">
        <Check label="Check" bind:checked tip="A check box with a tip beside it." />
        <Check label="Check disabled" checked={false} enabled={false} />
        <Check
          label="Check controlled (asks first)"
          checked={saved}
          controlled
          onchange={() => (asking = true)}
        />
      </div>
      {#if asking}
        <Confirm
          question="Switch it? Enter says yes, Escape cancels."
          yes="Yes, switch"
          danger
          onyes={() => {
            asking = false;
            saved = !saved;
            answer = 'Switched';
          }}
          oncancel={() => {
            asking = false;
            answer = 'Cancelled';
          }}
          testid="kit-confirm"
        />
      {/if}
      {#if answer}<p data-testid="kit-confirm-answer">{answer}</p>{/if}
      <div class="wrap">
        {#each picked as user (user.id)}
          <UserChip
            text={user.invited ? `${user.label} (invited)` : user.label}
            hue={hue(user.label)}
            remove="Remove {user.label}"
            onremove={() => (picked = picked.filter((other) => other.id !== user.id))}
          />
        {/each}
        <PlayerPicker
          choices={accounts.filter((user) => !picked.some((other) => other.id === user.id))}
          placeholder={picked.length === 0 ? 'Add a player…' : 'Add another…'}
          onpick={(user) => (picked = [...picked, user])}
          oninvite={async (address) =>
            decodeUserRef(JSON.stringify({ id: `u-${address}`, email: address })) ?? null}
          testid="kit-picker"
        />
      </div>
      <div class="wrap">
        <YamlChip fileName="alice.yaml" games="Hollow Knight" remove="Remove alice.yaml" onremove={() => {}} />
        <LockSwitch choice={lock} lockAllowed onchange={(next) => (lock = next)} testid="kit-lock" />
        <LockSwitch choice="open" lockAllowed={false} word={false} onchange={() => {}} />
      </div>
      <div class="wrap" style:max-width="480px">
        <StepSlider
          value={slider}
          first={1}
          last={5}
          label="Slots open"
          onchange={(n) => (slider = n)}
          testid="kit-slider"
        />
        <span>{slider}</span>
        <RangeSlider
          {...part}
          first={0}
          last={99}
          labels={{ low: 'At least', high: 'At most' }}
          onchange={(low, high) => (part = { low, high })}
        />
        <span>{part.low}–{part.high}</span>
      </div>
    </div>
  </Section>

  <Section title="Logs and searches" subtitle="LogView, FindingSteps, MarkedText, SlotTag">
    <div class="two">
      <LogView {log} empty="Nothing yet." height={260} accentGateway />
      <Panel>
        <div class="pad column">
          <div class="wrap">
            <FindingSteps
              text="{finding + 1} / 3"
              steps
              previous="Previous match"
              next="Next match"
              onstep={(by) => (finding = (finding + by + 3) % 3)}
            />
            <FindingSteps text="none" failed steps={false} previous="Previous" next="Next" onstep={() => {}} />
          </div>
          <p class="mono-line">
            <MarkedText text="Moon Pearl at the Moon Shrine, moon" marks={[0, 18, 31]} length={4} current={false} />
          </p>
          <p class="mono-line">
            <MarkedText text="The current finding's line: Moon" marks={[28]} length={4} current />
          </p>
          <div class="wrap">
            <SlotTag name="Alice" hue="var(--c-hue-1)" />
            <SlotTag name="Bob" hue="var(--c-hue-4)" />
            <SlotTag name="Testplayer" hue="var(--c-hue-7)" />
          </div>
        </div>
      </Panel>
    </div>
  </Section>

  <Section title="Surfaces">
    <div class="two">
      <Panel title="Panel" subtitle="With a subtitle">
        {#snippet actions()}
          <IconButton icon="EXPAND" label="Actions" onclick={() => {}} />
        {/snippet}
        <div class="pad column">
          <div class="wrap">
            {#each colours as colour (colour)}
              <Pill text={colour} color="var(--c-{colour})" />
            {/each}
            <Pill text="12" color="var(--c-progression)" icon="STAR" mark="MAP" />
            <Pill text="" color="var(--c-ok)" icon="FLAG" />
          </div>
          <ProgressBar fraction={progress} label="Progress" />
          <ProgressBar fraction={1} label="Done" />
          <ProgressBar fraction={0.6} dimmed label="Locked" />
          <div class="wrap">
            <SmallButton onclick={() => (progress = Math.min(1, progress + 0.1))}>+10 %</SmallButton>
            <SmallButton onclick={() => (progress = Math.max(0, progress - 0.1))}>−10 %</SmallButton>
            <Spinner />
            <Spinner size={16} color="var(--c-accent)" />
          </div>
        </div>
      </Panel>
      <Panel>
        <div class="pad column">
          <p>A panel without a title. Text at 14 px, the page's size.</p>
          <p class="muted small">Muted, 12.5 px.</p>
          <div class="divider"></div>
          <div class="wrap">
            <Tip text="A tip on any element: after a moment's rest of the pointer, below it.">
              <SmallButton onclick={() => {}}>Tip</SmallButton>
            </Tip>
            <span class="muted small">InfoTip</span>
            <InfoTip text="The little i beside an option: on hover, a tap, or the keyboard's focus." />
          </div>
          <div class="wrap">
            <Button onclick={() => (dialogOpen = true)}>Dialog</Button>
          </div>
        </div>
      </Panel>
    </div>
  </Section>

  <Section title="Icons" subtitle="{ICON_NAMES.length} icons">
    <div class="card pad icons">
      {#each ICON_NAMES as name (name)}
        <div class="icon-cell">
          <div class="sizes">
            <Icon {name} size={11} />
            <Icon {name} size={16} />
            <Icon {name} size={24} color="var(--c-accent)" />
          </div>
          <code>{name}</code>
        </div>
      {/each}
    </div>
  </Section>
</PageFrame>

<Dialog open={dialogOpen} title="Dialog" onclose={() => (dialogOpen = false)}>
  <DialogSection title="A part of it" />
  <p>Escape, the close button or a click beside the card closes it.</p>
  <div class="wrap gap-top">
    <Select label="Select in a dialog" options={fruits} selected={fruit} onselect={(value) => (fruit = value)} />
    <Button onclick={() => (dialogOpen = false)}>Close</Button>
  </div>
</Dialog>

<style>
  .top {
    display: flex;
    align-items: center;
    gap: 12px;
    padding: 16px 20px;
  }

  .grow {
    flex: 1;
    min-width: 0;
  }

  .name {
    font-size: calc(22px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
  }

  .muted {
    color: var(--c-muted);
  }

  .small {
    font-size: calc(12.5px * var(--font-text-scale));
  }

  .pad {
    padding: 16px;
  }

  .wrap {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 10px;
  }

  .column {
    display: flex;
    flex-direction: column;
    gap: 12px;
  }

  .gap-top {
    margin-top: 12px;
  }

  .fields {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(200px, 1fr));
    gap: 10px;
  }

  .mono-line {
    font-family: var(--font-mono);
    font-size: 12px;
    line-height: 1.4;
  }

  .two {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(300px, 1fr));
    gap: 16px;
  }

  .swatch {
    display: flex;
    align-items: center;
    gap: 6px;
  }

  .chip {
    width: 22px;
    height: 22px;
    border-radius: var(--r-6);
    box-shadow: inset 0 0 0 1px var(--c-border);
  }

  .chip.gradient {
    background: var(--g-brand);
  }

  code {
    font-family: var(--font-mono);
    font-size: 11.5px;
    color: var(--c-muted);
  }

  .icons {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(112px, 1fr));
    gap: 12px;
  }

  .icon-cell {
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 6px;
  }

  .sizes {
    display: flex;
    align-items: center;
    gap: 8px;
  }
</style>
