import { createClient } from "https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/+esm";
import { SUPABASE_URL, SUPABASE_ANON_KEY } from "./config.js";

const $ = (id) => document.getElementById(id);
const loginView = $("loginView"), appView = $("appView");
let supabase = null, currentUser = null, categories = [], features = [], settings = {};
let channel = null, toastTimer = null;

function toast(message, bad=false) {
  const el=$("toast"); el.textContent=message; el.className="toast show"+(bad?" bad":"");
  clearTimeout(toastTimer); toastTimer=setTimeout(()=>el.className="toast",2800);
}
function fail(message){ toast(message,true); }
function escapeHtml(value=""){return String(value).replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));}
function showLogin(){loginView.classList.remove("hidden");appView.classList.add("hidden");}
function showApp(){loginView.classList.add("hidden");appView.classList.remove("hidden");}
function setConnection(ok,text){$("connectionText").textContent=text;$("statusDot").classList.toggle("ok",ok);$("supabaseStatus").textContent=ok?"Đã kết nối":"Mất kết nối";$("realtimeStatus").textContent=ok?"Đang hoạt động":"Không hoạt động";}
function navigate(page){
  document.querySelectorAll(".page").forEach(p=>p.classList.add("hidden"));
  $("page-"+page).classList.remove("hidden");
  document.querySelectorAll(".nav-item").forEach(b=>b.classList.toggle("active",b.dataset.page===page));
  const names={overview:"Tổng quan",features:"Quản lý tính năng",categories:"Danh mục",settings:"Cài đặt Hub"};
  $("pageTitle").textContent=names[page];$("pageCrumb").textContent=names[page];
}
async function isAdmin(user){
  const {data,error}=await supabase.from("profiles").select("is_admin").eq("id",user.id).maybeSingle();
  if(error) throw error;
  return !!data?.is_admin;
}
async function start(){
  if(!SUPABASE_URL.startsWith("https://") || SUPABASE_ANON_KEY.startsWith("YOUR_")){
    $("loginError").textContent="Bạn cần cấu hình SUPABASE_URL và SUPABASE_ANON_KEY trong config.js trước.";
    return;
  }
  supabase=createClient(SUPABASE_URL,SUPABASE_ANON_KEY);
  const {data:{session}}=await supabase.auth.getSession();
  if(session) await enter(session.user);
}
async function enter(user){
  try{
    if(!(await isAdmin(user))){await supabase.auth.signOut();$("loginError").textContent="Tài khoản này chưa được cấp quyền Admin.";return;}
    currentUser=user;showApp();$("avatar").textContent=(user.email||"D").slice(0,1).toUpperCase();
    $("todayLabel").textContent=new Intl.DateTimeFormat("vi-VN",{dateStyle:"long"}).format(new Date());
    await loadAll();subscribeRealtime();setConnection(true,"Đã kết nối");
  }catch(e){showLogin();$("loginError").textContent="Không thể xác thực Admin: "+e.message;}
}
async function loadAll(){
  const [c,f,s]=await Promise.all([
    supabase.from("categories").select("*").order("sort_order"),
    supabase.from("features").select("*, categories(name)").order("created_at",{ascending:false}),
    supabase.from("app_settings").select("*").eq("id",1).maybeSingle()
  ]);
  if(c.error)throw c.error;if(f.error)throw f.error;if(s.error)throw s.error;
  categories=c.data||[];features=f.data||[];settings=s.data||{};
  renderAll();
}
function renderAll(){renderStats();renderFeatures();renderCategories();renderCategoryOptions();renderSettings();}
function renderStats(){
  $("statFeatures").textContent=features.length;$("statEnabled").textContent=features.filter(x=>x.enabled).length;
  $("statCategories").textContent=categories.length;$("statVersion").textContent=settings.version||"1.0.0";
}
function renderFeatures(){
  const q=$("featureSearch").value.toLowerCase(), cat=$("categoryFilter").value;
  const rows=features.filter(f=>(!q||(f.name+" "+(f.description||"")).toLowerCase().includes(q))&&(!cat||f.category_id===cat));
  $("featuresBody").innerHTML=rows.length?rows.map(f=>`<tr>
    <td><strong>${escapeHtml(f.name)}</strong><small>${escapeHtml(f.description||f.config_key)}</small></td>
    <td><span class="tag">${escapeHtml(f.categories?.name||"Chưa phân loại")}</span></td>
    <td><input class="toggle" type="checkbox" aria-label="Bật ${escapeHtml(f.name)}" data-toggle="${f.id}" ${f.enabled?"checked":""}></td>
    <td>${f.updated_at?new Date(f.updated_at).toLocaleDateString("vi-VN"):"—"}</td>
    <td><div class="row-actions"><button class="text-btn" data-edit-feature="${f.id}">Sửa</button><button class="text-btn" data-delete-feature="${f.id}">Xóa</button></div></td>
  </tr>`).join(""):`<tr><td colspan="5" class="empty">Chưa có tính năng phù hợp.</td></tr>`;
}
function renderCategories(){
  $("categoryGrid").innerHTML=categories.length?categories.map(c=>`<article class="category-card">
    <div class="category-icon">${escapeHtml(c.icon||"✦")}</div><h4>${escapeHtml(c.name)}</h4><p>${escapeHtml(c.description||"Chưa có mô tả")}</p>
    <footer><small>${features.filter(f=>f.category_id===c.id).length} tính năng</small><div><button class="text-btn" data-edit-category="${c.id}">Sửa</button><button class="text-btn" data-delete-category="${c.id}">Xóa</button></div></footer>
  </article>`).join(""):`<div class="panel muted">Chưa có danh mục. Hãy tạo danh mục đầu tiên.</div>`;
}
function renderCategoryOptions(){
  const opts=categories.map(c=>`<option value="${c.id}">${escapeHtml(c.name)}</option>`).join("");
  $("categoryFilter").innerHTML='<option value="">Tất cả danh mục</option>'+opts;
  $("featureCategory").innerHTML=opts;
}
function renderSettings(){
  $("hubName").value=settings.hub_name||"DUYU HUB";$("hubVersion").value=settings.version||"1.0.0";
  $("hubDescription").value=settings.description||"";$("hubAnnouncement").value=settings.announcement||"";
}
function subscribeRealtime(){
  if(channel)supabase.removeChannel(channel);
  channel=supabase.channel("duyu-hub-admin")
    .on("postgres_changes",{event:"*",schema:"public",table:"features"},loadAll)
    .on("postgres_changes",{event:"*",schema:"public",table:"categories"},loadAll)
    .on("postgres_changes",{event:"*",schema:"public",table:"app_settings"},loadAll)
    .subscribe(status=>{const ok=status==="SUBSCRIBED";setConnection(ok,ok?"Realtime đang hoạt động":"Đang kết nối...");});
}
function openFeature(id=null){
  const f=features.find(x=>x.id===id);
  $("featureDialogTitle").textContent=f?"Chỉnh sửa tính năng":"Thêm tính năng";
  $("featureId").value=f?.id||"";$("featureName").value=f?.name||"";
  $("featureCategory").value=f?.category_id||categories[0]?.id||"";
  $("featureDescription").value=f?.description||"";$("featureKey").value=f?.config_key||"";
  $("editDialog").showModal();
}
function openCategory(id=null){
  const c=categories.find(x=>x.id===id);
  $("categoryDialogTitle").textContent=c?"Chỉnh sửa danh mục":"Thêm danh mục";
  $("categoryId").value=c?.id||"";$("categoryName").value=c?.name||"";
  $("categoryDescription").value=c?.description||"";$("categoryIcon").value=c?.icon||"✦";
  $("categoryDialog").showModal();
}
$("loginForm").addEventListener("submit",async e=>{
  e.preventDefault();$("loginError").textContent="";
  try{const {data,error}=await supabase.auth.signInWithPassword({email:$("email").value,password:$("password").value});if(error)throw error;await enter(data.user);}
  catch(err){$("loginError").textContent=err.message;}
});
$("logoutBtn").addEventListener("click",async()=>{if(channel)await supabase.removeChannel(channel);await supabase.auth.signOut();showLogin();});
document.querySelectorAll(".nav-item").forEach(b=>b.addEventListener("click",()=>navigate(b.dataset.page)));
document.querySelectorAll("[data-goto]").forEach(b=>b.addEventListener("click",()=>navigate(b.dataset.goto)));
$("addFeatureBtn").addEventListener("click",()=>categories.length?openFeature():fail("Hãy tạo danh mục trước."));
$("addCategoryBtn").addEventListener("click",()=>openCategory());
$("featureSearch").addEventListener("input",renderFeatures);$("categoryFilter").addEventListener("change",renderFeatures);
document.querySelectorAll("[data-close]").forEach(b=>b.addEventListener("click",()=>b.closest("dialog").close()));
$("featuresBody").addEventListener("click",async e=>{
  const edit=e.target.closest("[data-edit-feature]"), del=e.target.closest("[data-delete-feature]");
  if(edit)openFeature(edit.dataset.editFeature);
  if(del&&confirm("Xóa tính năng này?")){const {error}=await supabase.from("features").delete().eq("id",del.dataset.deleteFeature);if(error)fail(error.message);else{toast("Đã xóa tính năng.");await loadAll();}}
});
$("featuresBody").addEventListener("change",async e=>{
  const id=e.target.dataset.toggle;if(!id)return;
  const {error}=await supabase.from("features").update({enabled:e.target.checked}).eq("id",id);
  if(error){fail(error.message);await loadAll();}else toast("Đã cập nhật trạng thái.");
});
$("featureForm").addEventListener("submit",async e=>{
  e.preventDefault();const id=$("featureId").value;
  const payload={name:$("featureName").value.trim(),category_id:$("featureCategory").value,description:$("featureDescription").value.trim(),config_key:$("featureKey").value.trim().toLowerCase().replace(/[^a-z0-9_]/g,"_")};
  const query=id?supabase.from("features").update(payload).eq("id",id):supabase.from("features").insert(payload);
  const {error}=await query;if(error){fail(error.message);return;}
  $("editDialog").close();toast("Đã lưu tính năng.");await loadAll();
});
$("categoryGrid").addEventListener("click",async e=>{
  const edit=e.target.closest("[data-edit-category]"),del=e.target.closest("[data-delete-category]");
  if(edit)openCategory(edit.dataset.editCategory);
  if(del){
    const count=features.filter(f=>f.category_id===del.dataset.deleteCategory).length;
    if(count){fail("Danh mục còn tính năng. Hãy chuyển hoặc xóa các tính năng trước.");return;}
    if(confirm("Xóa danh mục này?")){const {error}=await supabase.from("categories").delete().eq("id",del.dataset.deleteCategory);if(error)fail(error.message);else{toast("Đã xóa danh mục.");await loadAll();}}
  }
});
$("categoryForm").addEventListener("submit",async e=>{
  e.preventDefault();const id=$("categoryId").value;
  const payload={name:$("categoryName").value.trim(),description:$("categoryDescription").value.trim(),icon:$("categoryIcon").value.trim()||"✦"};
  const query=id?supabase.from("categories").update(payload).eq("id",id):supabase.from("categories").insert(payload);
  const {error}=await query;if(error){fail(error.message);return;}
  $("categoryDialog").close();toast("Đã lưu danh mục.");await loadAll();
});
$("settingsForm").addEventListener("submit",async e=>{
  e.preventDefault();const payload={id:1,hub_name:$("hubName").value.trim(),version:$("hubVersion").value.trim(),description:$("hubDescription").value.trim(),announcement:$("hubAnnouncement").value.trim()};
  const {error}=await supabase.from("app_settings").upsert(payload);if(error){fail(error.message);return;}toast("Đã lưu cài đặt.");await loadAll();
});
start().catch(e=>{$("loginError").textContent=e.message;});
