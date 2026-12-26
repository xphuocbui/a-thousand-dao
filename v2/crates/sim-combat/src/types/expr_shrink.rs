//! `shrink_to_fit` implementations for effect/expression definitions in [`super::expr`].

use super::expr::{
    ActionDef, CondDef, CounterDef, EffectDef, FilterDef, LastActWindowSpec, StateDef,
};

impl FilterDef {
    /// Releases spare capacity on all filter vectors.
    pub fn shrink_to_fit(&mut self) {
        self.status_hashes.shrink_to_fit();
        self.tags.shrink_to_fit();
        self.not_tags.shrink_to_fit();
        self.not_art_ids.shrink_to_fit();
    }
}

impl CondDef {
    /// Releases spare capacity recursively.
    pub fn shrink_to_fit(&mut self) {
        for sub in &mut self.any {
            sub.shrink_to_fit();
        }
        self.any.shrink_to_fit();
    }
}

impl LastActWindowSpec {
    /// Releases spare capacity on periodic hit templates.
    pub fn shrink_to_fit(&mut self) {
        self.hits.shrink_to_fit();
    }
}

impl ActionDef {
    /// Releases spare capacity on all nested vectors and boxed sub-structs.
    pub fn shrink_to_fit(&mut self) {
        self.mod_entries.shrink_to_fit();
        if let Some(f) = self.mod_filt.as_deref_mut() {
            f.shrink_to_fit();
        }
        if let Some(f) = self.temp_mod_filt.as_deref_mut() {
            f.shrink_to_fit();
        }
        if let Some(f) = self.next_cost_filt.as_deref_mut() {
            f.shrink_to_fit();
        }
        if let Some(w) = self.window_spec.as_deref_mut() {
            w.shrink_to_fit();
        }
        for sub in &mut self.then_actions {
            sub.shrink_to_fit();
        }
        self.then_actions.shrink_to_fit();
        for sub in &mut self.otherwise_actions {
            sub.shrink_to_fit();
        }
        self.otherwise_actions.shrink_to_fit();
    }
}

impl EffectDef {
    /// Releases spare capacity on strings, vectors, and nested filters/actions.
    pub fn shrink_to_fit(&mut self) {
        self.id.shrink_to_fit();
        if let Some(f) = self.filter.as_deref_mut() {
            f.shrink_to_fit();
        }
        for c in &mut self.conds {
            c.shrink_to_fit();
        }
        self.conds.shrink_to_fit();
        for a in &mut self.actions {
            a.shrink_to_fit();
        }
        self.actions.shrink_to_fit();
    }
}

impl StateDef {
    /// Releases spare capacity on strings and vectors.
    pub fn shrink_to_fit(&mut self) {
        self.id.shrink_to_fit();
        self.mods.shrink_to_fit();
        self.suppress_art_hashes.shrink_to_fit();
        self.tags.shrink_to_fit();
        self.coexists_with_hashes.shrink_to_fit();
    }
}

impl CounterDef {
    /// Releases spare capacity on the counter identifier string.
    pub fn shrink_to_fit(&mut self) {
        self.id.shrink_to_fit();
    }
}
